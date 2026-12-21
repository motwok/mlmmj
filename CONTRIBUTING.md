# Contributing to the mlmmj container

Thanks for your interest!

This project follows a [Code of Conduct](CODE_OF_CONDUCT.md); please be respectful.

> **Security issue?** Do **not** open a public issue; report it privately, see [SECURITY.md](SECURITY.md).

## Ways to contribute

- **Bug reports** and **feature requests**: [open an issue](https://github.com/motwok/mlmmj/issues)
- **Pull requests** are welcome, see below.

## Pull requests

- For anything larger than a small fix, open an issue first so the approach can be agreed on.
- Keep a pull request focused on one change. Work on a branch of your fork and target `master`.
- Use a Conventional Commit style title, for example `feat: ...`, `fix: ...`, `docs: ...`.
- Write code, comments and documentation in English. New packages in the image need to be agreed in an
  issue first.
- Do not put raw non-ASCII characters into source code; write them as escape sequences (`\uXXXX`).
- Diagrams in Markdown are Mermaid, not ASCII art.
- The build, including shellcheck, the unit tests and the smoke test, must be green.
- Line coverage of the scripts (`bin/mlmmj-container`, `bin/mlmmj-pipe`, `web/mlmmj-web`) stays at
  100 %. Add unit tests in `tests/unit/run.sh` for every change.

Run the checks locally:

```sh
shellcheck -s sh bin/mlmmj-container bin/mlmmj-pipe web/mlmmj-web tests/smoke/run.sh tests/unit/run.sh tools/packages.sh
docker build -t mlmmj-unit tests/unit
docker run --rm -v "$PWD:/w" -w /w -e COVERAGE=/w/coverage mlmmj-unit sh tests/unit/run.sh
docker build -t mlmmj:test . && docker build -f web/Dockerfile -t mlmmj-web:test .
IMAGE=mlmmj:test WEB_IMAGE=mlmmj-web:test sh tests/smoke/run.sh
```

The coverage report is in `coverage/kcov-merged/index.html`.

By submitting a pull request you agree that your contribution is licensed under the
**GNU AGPL v3** (see [LICENSE](LICENSE)).

## Writing a good bug report

Please include what happened and what you expected, the image tag or digest, the host platform and
Docker version, the relevant environment variables (without passwords) and the container log
(`docker logs <container>`). Remove addresses you do not want to make public.

## Support Me

If this container helps you, you can support it: [Buy Me a Coffee](https://ko-fi.com/motwok)
