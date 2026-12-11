# benchmark_site

The report of a load sweep as a static site, built with
[Jaspr](https://jaspr.site). The build renders every chart as SVG, so the page
reads without script. A wasm client then loads the data of the sweep and runs
the switches of the page.

## Build

`bench site` builds the site of a sweep into a directory, one `--machine` a
machine with the output directory of its run:

```sh
cd packages/benchmark
dart run bin/bench.dart site sweep-out/site \
  --machine <run directory> --machine <run directory>
```

It writes the data file of the sweep to `site/web/data.json`, builds the site
with its wasm client, and copies the six files a server needs to the directory.
A machine takes its id and label from the maker of its CPU and its instance
type in machine.txt: `intel` and `Intel, c4-standard-48`, say.
`--machine <id>=<label>=<run directory>` names it otherwise. The page gives the
days the runs took, from their boots.txt and complete.txt, unless `--when` says
when the sweep ran.

`--exclude` takes a regular expression and leaves out the targets, kernel rows
and software whose name it matches. `--only` keeps just the targets whose name
it matches, with their WebSocket runs and kernel rows. The software of a server
with no target in the file stays out, such as rustc without hyper and
tungstenite. The micro benchmarks stay as they are.

`--public` leaves out the servers whose results are private, which
`privateServers` in `lib/src/sweep/report.dart` lists, and fails when the name
of one is still in the file. Without it, a file that holds one says on the page
that it is not for sharing.

`--any-path` leaves out the base tag of the page, so the page works under
whatever path serves it. `--meta <name>=<content>` adds a meta tag right after
the title.

To work on the site, `site-data` writes just the data file, with the same
options but the directory, and Jaspr builds the site into `build/jaspr`:

```sh
dart run bin/bench.dart site-data site/web/data.json --machine <run directory>
cd site
dart pub get
dart run jaspr_cli:jaspr build --experimental-wasm
python3 -m http.server --bind 127.0.0.1 --directory build/jaspr 8790
```

The page expects to be served at `/`. For a site under a path, pass the path
with a slash at both ends to the build:
`--dart-define=site.base=/benchmarks/`.

## Test

```sh
dart test
```
