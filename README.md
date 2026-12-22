# texi2md

Convert a Texinfo file to UTF-8 CommonMark with embedded HTML. The output
requires no GitHub Flavored Markdown extensions. Use a renderer that allows
raw HTML to display tables, footnotes and other embedded elements.

```sh
./texi2md manual.texi > manual.md
./texi2md -I includes -o manual.md manual.texi
printf '@strong{Hello}\n' | ./texi2md
```

The program uses the Perl modules shipped with GNU Texinfo 7.3 and the
`HTML::Parser` distribution (including `HTML::Entities`). It searches
Perl's module path, `/usr/local/share/texi2any` and `/usr/share/texi2any`.
For other installations, set `PERL5LIB` to the directory containing
`Texinfo/Parser.pm`. Run the tests with `prove t`.

The parser setup comes from GNU `texi2any`. The writer uses the Texinfo
Perl modules in process. It renders ordinary headings, paragraphs, lists,
links and fenced examples using CommonMark syntax. All tables use HTML,
including simple tables and tables without a header row.

Footnotes use linked HTML superscripts and a numbered list at the end of
the document. Each note links back to its reference. Prose and tables share
one numbering sequence, even in renderers without a footnote extension.

For richer structures the writer embeds fragments from Texinfo's HTML
converter. These include title pages, menus, tables of contents, indexes,
definitions, figures and captions, math and formatted examples.
Internal links use HTML anchors. Cross-manual links point to HTML
manuals, which you need to make available separately. Image paths default
to a PNG extension.

## GitHub compatibility

The converter selects the HTML branch of format conditionals. It filters
generated HTML and explicit `@html` and `@inlineraw{html,...}` fragments to
a conservative subset checked against GitHub's Markdown renderer. Literal
code examples are left alone.

Unsupported tags are replaced or unwrapped. For example, an abbreviation
becomes a span with a title. Local anchor IDs and links use lowercase,
with numeric suffixes for case collisions.

Inline `style` attributes preserve formatting in renderers that support
CSS. GitHub strips these attributes. Alignment uses `align` where possible,
custom list markers fall back to ordinary bullets, and page breaks appear
as horizontal rules. Embedded stylesheets are omitted.

This compatibility filter is intended for trusted manuals. It does not
sanitize arbitrary Markdown for publication outside GitHub.

Licensed under the GNU GPL version 3 or later. See [COPYING](COPYING).
