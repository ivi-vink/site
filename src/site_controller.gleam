//// The site controller for hub-ctrl-man. One pass fetches `SITE_REF` from
//// `SITE_REPO`, and when the commit is neither published nor known to fail,
//// builds the `site/` package and publishes it as a release under
//// `SITE_DIRECTORY`:
////
//// ```
//// releases/<commit>/server/   the erlang-shipment
//// releases/<commit>/dist/     the static site
//// current -> releases/<commit>
//// revision                    the commit that current points to
//// ```
////
//// The checkout lives in `SITE_WORK_DIRECTORY/checkout`, next to
//// `failed-revision` and Gleam's package cache (`XDG_CACHE_HOME`).

import gleam/list
import gleam/result
import gleam/string
import simplifile

type Config {
  Config(repo: String, ref: String, work: String, site: String)
}

/// The hub-ctrl-man controller contract: read the inputs, return the pass.
pub fn new() -> Result(fn() -> Result(Nil, List(String)), String) {
  use repo <- result.try(env("SITE_REPO"))
  use ref <- result.try(env("SITE_REF"))
  use work <- result.try(env("SITE_WORK_DIRECTORY"))
  use site <- result.try(env("SITE_DIRECTORY"))
  let config = Config(repo:, ref:, work:, site:)
  Ok(fn() { pass(config) })
}

fn env(name: String) -> Result(String, String) {
  case getenv(name) {
    Ok("") | Error(Nil) -> Error(name <> " is not set")
    Ok(value) -> Ok(value)
  }
}

@external(erlang, "site_controller_ffi", "getenv")
fn getenv(name: String) -> Result(String, Nil)

pub type Action {
  /// `revision` names the fetched commit and its release exists.
  UpToDate
  /// The fetched commit failed before; wait for a new one.
  KnownBad
  Build
}

/// What a pass does with the fetched commit. Unknown files read as "".
pub fn decide(
  fetched fetched: String,
  revision revision: String,
  failed failed: String,
  release_exists release_exists: Bool,
) -> Action {
  case fetched == revision && release_exists, fetched == failed {
    True, _ -> UpToDate
    False, True -> KnownBad
    False, False -> Build
  }
}

/// Releases to delete after publishing `new`: all but `new` and `previous`.
pub fn stale_releases(
  existing: List(String),
  new new: String,
  previous previous: String,
) -> List(String) {
  list.filter(existing, fn(release) { release != new && release != previous })
}

/// Each command gets 15 minutes.
const timeout_ms = 900_000

/// Lines of failed output kept in the error.
const tail_lines = 20

fn pass(c: Config) -> Result(Nil, List(String)) {
  let checkout = c.work <> "/checkout"
  let failed_file = c.work <> "/failed-revision"
  let revision_file = c.site <> "/revision"
  let git = fn(args) { run("git", args, checkout) }

  use _ <- result.try(
    simplifile.create_directory_all(checkout) |> file_error(checkout),
  )
  use _ <- result.try(case simplifile.is_directory(checkout <> "/.git") {
    Ok(True) -> Ok("")
    _ -> git(["init", "--quiet"])
  })
  use _ <- result.try(git(["fetch", "--quiet", "--depth", "1", c.repo, c.ref]))
  use commit <- result.try(git(["rev-parse", "FETCH_HEAD"]))
  let commit = string.trim(commit)
  let previous = read(revision_file)
  let release = c.site <> "/releases/" <> commit

  case
    decide(
      fetched: commit,
      revision: previous,
      failed: read(failed_file),
      release_exists: simplifile.is_directory(release) == Ok(True),
    )
  {
    UpToDate | KnownBad -> Ok(Nil)
    Build -> {
      use _ <- result.try(git(["checkout", "--quiet", "--force", commit]))
      use _ <- result.try(git(["clean", "-ffdxq", "-e", "/site/build"]))
      use _ <- result.try(
        build(checkout <> "/site", c.work)
        |> result.map_error(fn(error) {
          let _ = simplifile.write(failed_file, commit)
          error
        }),
      )
      publish(c.site, checkout <> "/site", commit, previous)
    }
  }
}

fn build(dir: String, cache: String) -> Result(Nil, List(String)) {
  let gleam = fn(args) {
    run_env("gleam", args, dir, [#("XDG_CACHE_HOME", cache)])
  }
  use _ <- result.try(gleam(["run", "-m", "site/build"]))
  use _ <- result.try(gleam(["export", "erlang-shipment"]))
  Ok(Nil)
}

/// Copies the build into `releases/<commit>`, points `current` at it, then
/// writes `revision`. Both switches are renames, so readers never see a
/// half-written link or file.
fn publish(
  site: String,
  source: String,
  commit: String,
  previous: String,
) -> Result(Nil, List(String)) {
  let releases = site <> "/releases"
  let release = releases <> "/" <> commit
  let _ = simplifile.delete(release)
  use _ <- result.try(
    simplifile.create_directory_all(release) |> file_error(release),
  )
  // cp keeps the shipment's executable bits; simplifile's copy does not.
  use _ <- result.try(run(
    "cp",
    ["-R", source <> "/build/erlang-shipment", release <> "/server"],
    site,
  ))
  use _ <- result.try(run(
    "cp",
    ["-R", source <> "/dist", release <> "/dist"],
    site,
  ))

  let link = site <> "/current.tmp"
  let _ = simplifile.delete(link)
  use _ <- result.try(
    simplifile.create_symlink(to: "releases/" <> commit, from: link)
    |> file_error(link),
  )
  use _ <- result.try(
    simplifile.rename(link, site <> "/current") |> file_error(link),
  )

  let tmp = site <> "/revision.tmp"
  use _ <- result.try(simplifile.write(tmp, commit <> "\n") |> file_error(tmp))
  use _ <- result.try(
    simplifile.rename(tmp, site <> "/revision") |> file_error(tmp),
  )

  simplifile.read_directory(releases)
  |> result.unwrap([])
  |> stale_releases(new: commit, previous:)
  |> list.each(fn(old) { simplifile.delete(releases <> "/" <> old) })
  Ok(Nil)
}

fn read(path: String) -> String {
  simplifile.read(path) |> result.unwrap("") |> string.trim
}

fn file_error(r: Result(a, simplifile.FileError), path: String) {
  result.map_error(r, fn(e) { [path <> ": " <> simplifile.describe_error(e)] })
}

fn run(command: String, args: List(String), dir: String) {
  run_env(command, args, dir, [])
}

/// Runs a command and keeps the last lines of its output as the error.
fn run_env(
  command: String,
  args: List(String),
  dir: String,
  env: List(#(String, String)),
) -> Result(String, List(String)) {
  ffi_run(command, args, dir, env, timeout_ms)
  |> result.map_error(fn(output) {
    let lines = string.split(string.trim_end(output), "\n")
    [
      string.join([command, ..args], " ") <> " failed:",
      ..list.drop(lines, list.length(lines) - tail_lines)
    ]
  })
}

@external(erlang, "site_controller_ffi", "run")
fn ffi_run(
  command: String,
  args: List(String),
  dir: String,
  env: List(#(String, String)),
  timeout_ms: Int,
) -> Result(String, String)
