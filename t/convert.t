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

sub without_styles {
    my ($markdown) = @_;
    $markdown =~ s/ style="[^"]*"//g;
    return $markdown;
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
<a id="top"></a>

# Sample

Copyright © 2026

See [details](#a-node).

<a id="a-node"></a>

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
is $md, <<'MD', 'indent lists, choose a safe code fence and use HTML for simple tables';
# Blocks

3. one
4. two

   - nested

````perl
  print "@";
```
````

<table>
<thead><tr><th width="50%">Name</th><th width="50%">Value</th></tr></thead>
<tbody><tr><td width="50%">a</td><td width="50%">b</td></tr>
</tbody>
</table>
MD

($status, $md, $errors) = run_converter(<<'TEXI');
@multitable {foo} {bar}
@item @strong{A} @tab @code{x|y} @footnote{Info.}
@end multitable

~~literal~~ | [x] test
TEXI
is $status, 0, 'convert a headerless table' or diag $errors;
unlike $md, qr/<thead>|^\s*\|/m, 'no synthetic header or pipe table';
like $md, qr{<td><strong>A</strong></td><td><code>x\|y</code>}, 'HTML cell formatting preserves literal pipes';
like $md, qr{href="#foot1".*?</table>.*?<li id="foot1"><p>Info\.}s, 'table footnote uses HTML throughout';
like $md, qr/\Q\~\~literal\~\~ \| \[x\] test\E/, 'escape extension syntax in prose';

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
is join('', <$result>), <<'MD', 'expand values and collect HTML footnotes';
Widget <a id="docf1" href="#foot1"><sup>1</sup></a>

<hr>
<ol>
<li id="foot1"><p>Note. <a title="Back to reference 1" href="#docf1">&#8617;</a></p></li>
</ol>
MD
close $result;

($status, $md, $errors) = run_converter(<<'TEXI');
First@footnote{An @emph{ordinary} note.}
@table @code
@item key
Second@footnote{A table note.}
@end table
Third@footnote{Another @code{note}.}
TEXI
is $status, 0, 'convert mixed footnotes' or diag $errors;
unlike $md, qr/\[\^/, 'no Markdown footnote syntax';
is_deeply [$md =~ /<sup>(\d+)<\/sup>/g], [1, 2, 3], 'one reference sequence';
is_deeply [$md =~ /<li id="foot(\d+)"/g], [1, 2, 3], 'one ordered note per reference';
is_deeply [$md =~ /href="#docf(\d+)"/g], [1, 2, 3], 'backlink to every reference';
like $md, qr/<em>ordinary<\/em>.*A table note.*<code>note<\/code>/s, 'note formatting and order';

($status, $md, $errors) = run_converter("\@strong{broken\n");
isnt $status, 0, 'fail on malformed input';
like $errors, qr/strong/, 'report parser diagnostics';
is $md, '', 'no partial output after a parse error';

($status, $md, $errors) = run_converter(<<'TEXI');
@settitle Example
@titlepage
@title A manual
@author A Writer
@end titlepage
@contents
@node Top
@top Book
@menu
* Intro:: Begin here
@end menu
@node Intro
@chapter Introduction
@section Details
@cindex testing
@float Figure,diagram
@caption{A diagram}
@image{drawing,,,Description,svg}
@end float
@listoffloats Figure
@deffn Function frob arg
Does @emph{something}.
@end deffn
@printindex cp
@printindex fn
TEXI
is $status, 0, 'convert structured manual' or diag $errors;
like $md, qr/<h1>A manual<\/h1>.*A Writer/s, 'title page';
like $md, qr/Table of Contents.*href="#details"/s, 'generated contents';
like $md, qr/<table>.*href="#intro".*Begin here/s, 'menu with description';
like $md, qr/^## Introduction$/m, 'keep Markdown headings';
like $md, qr/<div id="diagram">.*src="drawing.svg".*A diagram/s, 'captioned float';
like $md, qr/<dl>.*href="#diagram"/s, 'list of floats';
like $md, qr/<dl>.*frob.*<em>something<\/em>/s, 'definition with nested HTML';
unlike $md, qr/\s(?:class|data-\w+)=/, 'no dependency on Texinfo classes or data attributes';
like $md, qr/href="#index-testing"/, 'concept index';
like $md, qr/href="#index-frob"/, 'function index';
my %ids = map { $_ => 1 } $md =~ / id="([^"]+)"/g;
my @links = $md =~ /href="#([^"]+)"/g;
is_deeply [grep { !$ids{$_} } @links], [], 'all local HTML links have targets';

($status, $md, $errors) = run_converter(<<'TEXI');
@ifhtml
Formatted @strong{prose}.
@end ifhtml
@ifnothtml
excluded
@end ifnothtml
@html
<aside>Raw HTML</aside>
@end html
@center H@sub{2}O @sup{2}
@inlinefmtifelse{html,selected,excluded} @inlineraw{html,<b>raw</b>}
@xref{Other,,Elsewhere,manual}.
@enumerate b
@item Second
@end enumerate
@table @code
@item option
One @footnote{Inside table.}
@end table
@cartouche
Boxed @strong{text}
@end cartouche
@displaymath
x + y
@end displaymath
TEXI
is $status, 0, 'convert mixed HTML and Markdown' or diag $errors;
like $md, qr/<div align="center" style="text-align:\s*center"/, 'CSS supplements HTML alignment';
like $md, qr/<table style="border-style: solid/, 'keep cartouche styling';
like $md, qr/<pre style="[^"]*font-style: italic/, 'keep math styling';
$md = without_styles($md);
like $md, qr/Formatted \*\*prose\*\*/, 'Markdown inside HTML conditional';
unlike $md, qr/excluded/, 'skip unselected format branches';
like $md, qr/<blockquote>Raw HTML<\/blockquote>/, 'raw HTML block uses a supported tag';
like $md, qr/selected <b>raw<\/b>/, 'inline HTML and conditional text';
like $md, qr/<div align="center">H<sub>2<\/sub>O <sup>2<\/sup>/, 'alignment and scripts';
like $md, qr/href="manual\.html#Other">Elsewhere/, 'external manual reference';
like $md, qr/<ol [^>]*type="a" start="2">/, 'lettered enumeration';
like $md, qr/<dl>.*<code>option<\/code>/s, 'formatted table terms';
like $md, qr/href="#foot1".*id="foot1".*Inside table\./s, 'HTML footnotes are retained';
like $md, qr/<table>.*Boxed <strong>text<\/strong>/s, 'boxed text';
like $md, qr/<pre>x \+ y/s, 'display math';

($status, $md, $errors) = run_converter(<<'TEXI');
@html
<figure class="outer" onclick="ignored"><img src="test.png" alt="A &amp; B" width="40">
<figcaption><abbr title="A &quot;term&quot;">ABC</abbr></figcaption></figure>
<script>ignored</script><style>ignored</style><custom>visible</custom>
<a href="#Case">first</a><a href="#case">second</a>
<div id="Case">A</div><div id="case">B</div>
<a href="javascript:ignored">plain</a>
@end html
@inlineraw{html,<small class="ignored">small</small>}
@page
@verbatim
<aside class="literal">example</aside>
@end verbatim
TEXI
is $status, 0, 'convert raw HTML fragments' or diag $errors;
like $md, qr/<span style="font-size: smaller;">small<\/span>/, 'keep font sizing on a supported tag';
like $md, qr/<hr style="break-after: page">/, 'page break with a visible fallback';
$md = without_styles($md);
like $md, qr/<img src="test.png" alt="A &amp; B" width="40">/, 'preserve image attributes and entities';
like $md, qr/<p><span title="A &quot;term&quot;">ABC<\/span><\/p>/, 'replace unsupported tags';
like $md, qr/visible/, 'unknown wrapper retains visible text';
unlike $md, qr/ignored|<(?:figure|custom|script|style|small|abbr)\b| style=/, 'filter blocks and inline raw HTML';
like $md, qr/<span>small<\/span>.*<hr>/s, 'inline fallback and page break';
like $md, qr/href="#case".*href="#case-1".*id="case".*id="case-1"/s, 'case-only IDs stay distinct';
like $md, qr/<aside class="literal">example<\/aside>/, 'leave verbatim code alone';

($status, $md, $errors) = run_converter(<<'TEXI');
@html
<p style="text-align: right;
font-family: &quot;A|B&quot;">Right</p>
@end html
@itemize @minus
@item Entry
@end itemize
TEXI
is $status, 0, 'convert multiline styles and custom markers' or diag $errors;
like $md, qr/style="text-align: right;&#10;font-family: &quot;A&#124;B&quot;"/,
    'encode quotes, newlines and pipe delimiters inside styles';
like $md, qr/<ul style="list-style-type:/, 'custom marker uses inline CSS';
is without_styles($md), <<'MD', 'style removal preserves alignment, list structure and text';
<p align="right">Right</p>

<ul>
<li>Entry
</li></ul>
MD
done_testing;
