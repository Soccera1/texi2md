# texi2md

Convert a Texinfo file to UTF-8 Markdown with a Perl command-line program.

```sh
./texi2md manual.texi > manual.md
./texi2md -I includes -o manual.md manual.texi
printf '@strong{Hello}\n' | ./texi2md
```

The program uses the Perl modules shipped with GNU Texinfo 7.3. It searches
Perl's module path, `/usr/local/share/texi2any` and `/usr/share/texi2any`.
For other installations, set `PERL5LIB` to the directory containing
`Texinfo/Parser.pm`. Run the tests with `prove t`.

The parser setup comes from GNU `texi2any`. The Markdown writer walks the
parse tree directly and uses Texinfo's text and node identifier converters.
It selects the plaintext branch of format conditionals. No external converter
is invoked.

Headings, lists, fenced examples, links, footnotes and pipe tables are
supported. Node targets use HTML anchors. Menus, generated indexes, title
pages and raw output for other formats are omitted. Cross-manual references
become text. Images default to a PNG path when no extension is given.

Licensed under the GNU GPL version 3 or later. See [COPYING](COPYING).
