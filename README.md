# site

The blog, rebuilt and served by the hub from this repo.

Two Gleam packages, both on the Erlang target:

- `/` is `site_controller`, a library imported by hub-ctrl-man as a git
  dependency. It exports the controller contract,
  `new() -> Result(fn() -> Result(Nil, List(String)), String)`, and depends
  only on stdlib and simplifile. It sits at the root because a Gleam git
  dependency is the root package.
- `site/` is `site`, built on the hub by the controller:
  - `gleam run -m site/build` runs Blogatto: posts from `blog/`, pages,
    RSS, sitemap, robots.txt and `static/` (such as `cv.pdf`) into `dist/`.
  - `site.main` is the server: mist on `127.0.0.1:$PORT`, files from
    `$DIST_DIRECTORY`, Lustre's client runtime under `/lustre/`, and the
    counter server component's WebSocket at `/ws/counter`.

## Controller pass

Inputs: `SITE_REPO`, `SITE_REF`, `SITE_WORK_DIRECTORY`, `SITE_DIRECTORY`.
It fetches the ref into `$SITE_WORK_DIRECTORY/checkout`, skips commits that
are already published or in `$SITE_WORK_DIRECTORY/failed-revision`, then in
`site/` runs `gleam run -m site/build` and `gleam export erlang-shipment`
(15 minutes each, `XDG_CACHE_HOME=$SITE_WORK_DIRECTORY`). It publishes:

```
$SITE_DIRECTORY/releases/<commit>/server/   the erlang-shipment
$SITE_DIRECTORY/releases/<commit>/dist/     the static site
$SITE_DIRECTORY/current -> releases/<commit>
$SITE_DIRECTORY/revision                    written last; the restart signal
```

The previous release is kept, older ones are deleted. The build needs
`git`, `gleam` and `rebar3` on `PATH`.

Serve a release with
`PORT=1413 DIST_DIRECTORY=$SITE_DIRECTORY/current/dist $SITE_DIRECTORY/current/server/entrypoint.sh run`.

## Local

```sh
gleam test                                  # controller decision logic
cd site && gleam run -m site/build          # writes site/dist
SITE_REPO=file://$PWD SITE_REF=main SITE_WORK_DIRECTORY=/tmp/w \
  SITE_DIRECTORY=/tmp/s gleam dev           # one controller pass
```
