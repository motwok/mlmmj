# Accessibility

Readers use a newsletter only by mail, with the mail program they already have. The owner of a list
also sends and releases issues by mail. There is an optional web interface for the settings.

## Using it

- **Subscribe, confirm, unsubscribe, release an issue:** plain mails and replies, no web page needed.
- **Texts and settings of a list:** files in the volume, editable with any text editor, or the optional
  web interface.
- **Log:** plain text lines, no color.

## Known limitations

- **Web interface:** it is the Debian package `mlmmj-php-web-admin`; its pages are not part of this
  repository. The pages do not state their language, the input fields are not linked to their labels, and
  the tables have no header cells. When you move with Tab, a screen reader announces only "row 6, check box,
  not checked", not the name of the setting, and the "Remove" buttons do not say which subscriber they
  remove. Workaround: read the page line by line, where the name comes before the field, or edit the files
  of the list in the volume, see [docs/configuration.md](docs/configuration.md).
- **Diagrams:** the documentation contains Mermaid diagrams, which screen readers may not read in a useful
  way. The text around each diagram says the same; if something is missing there, please report it.
- **Language:** the web interface and the documentation are in English only.

## Reporting a barrier

If something in the mlmmj container or its documentation is hard or impossible for you to use, please open a
[bug report](https://github.com/motwok/mlmmj/issues/new?template=bug_report.yml). You do not need to
tell anything about a disability. Helpful, as far as you can:

- what you wanted to do and what happened instead
- the version of the mlmmj container and your operating system
- the assistive technology you use, if any, and its version

Screenshots and recordings are optional. If a required field of the form does not fit, write "n/a".

Reports get the
[`accessibility`](https://github.com/motwok/mlmmj/issues?q=is%3Aissue+label%3Aaccessibility) label. If
there is a workaround, it is posted in the issue. This is a single-maintainer project, so there is no
promised time for a fix.

## Tested environments

Tested on 2026-12-22 with the screen reader NVDA 2026.3.3 on Windows 11, using the text it speaks and
sends to a braille display:

- `mlmmj-container lists` in a console window: read out completely.
- Web interface in Microsoft Edge, pages for the settings and the subscribers: usable line by line, with the
  limitations named above.

The page for the texts was not tested. No other screen reader and no physical braille display has been
tested, and no conformance with a standard such as WCAG is claimed. Reports about what works and what does
not are welcome.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). For changes to output or documentation:

- Output stays readable as plain text, line by line, without color, animation or redrawing.
- Nothing may be possible only in the web interface.
- Images get an alternative text (an empty one if they are only decoration), and a diagram is also
  explained in the text.

## Maintenance

The maintainer ([@motwok](https://github.com/motwok)) keeps this page up to date. If something here is
wrong or missing, please open an issue.
