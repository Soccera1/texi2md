use strict;
use warnings;
use Test::More;
use File::Temp qw(tempdir);
use FindBin;
use IPC::Open3;
use Symbol qw(gensym);

sub run_converter {
    my ($source, @args) = @_;
    my $err = gensym;
    my $pid = open3(my $in, my $out, $err, $^X, "$FindBin::Bin/../texi2md", @args);
    print $in $source;
    close $in;
    local $/;
    my $markdown = <$out> // '';
    my $errors = <$err> // '';
    waitpid $pid, 0;
    return ($?, $markdown, $errors);
}

my ($status, $md, $errors) = run_converter(<<'TEXI');
\input texinfo
@settitle Sample
@copying
Copyright @copyright{} 2026
@end copying
@node Top
@top Sample
@insertcopying
@tex
hidden
@end tex
@xref{A node,,details}.
@node A node
@chapter Getting started
@section Syntax
@strong{Try @code{a_b}} and @emph{café}. @@ @{x@}
@url{https://example.org,Example}
@image{logo,,,Logo,svg}
@bye
TEXI
is $status, 0, 'read standard input' or diag $errors;
is $md, <<'MD', 'render nodes, headings, special characters and links';
<a id="Top"></a>

# Sample

Copyright © 2026

See [details](#A-node).

<a id="A-node"></a>

## Getting started

### Syntax

**Try `a_b`** and *café*. @ {x}
[Example](https://example.org)
![Logo](logo.svg)
MD

($status, $md, $errors) = run_converter(<<'TEXI');
@chapter Blocks
@enumerate 3
@item one
@item two
@itemize
@item nested
@end itemize
@end enumerate
@example perl
  print "@@";
```
@end example
@multitable @columnfractions .5 .5
@headitem Name @tab Value
@item a @tab b
@end multitable
TEXI
is $status, 0, 'convert blocks' or diag $errors;
is $md, <<'MD', 'indent lists and choose a safe code fence';
# Blocks

3. one
4. two

   - nested

````perl
  print "@";
```
````

| Name | Value |
| --- | --- |
| a | b |
MD

my $dir = tempdir(CLEANUP => 1);
open my $part, '>', "$dir/part.texi" or die $!;
print $part '@value{name} @footnote{Note.}', "\n";
close $part;
open my $main, '>', "$dir/main file.texi" or die $!;
print $main "\@set name Widget\n\@include part.texi\n";
close $main;
($status, $md, $errors) = run_converter('', '-o', "$dir/out.md", "$dir/main file.texi");
is $status, 0, 'convert a file with a relative include' or diag $errors;
is $md, '', 'file output leaves stdout empty';
open my $result, '<', "$dir/out.md" or die $!;
is join('', <$result>), "Widget [^1]\n\n[^1]: Note.\n", 'expand values and collect footnotes';
close $result;

($status, $md, $errors) = run_converter("\@strong{broken\n");
isnt $status, 0, 'fail on malformed input';
like $errors, qr/strong/, 'report parser diagnostics';
is $md, '', 'no partial output after a parse error';
done_testing;
