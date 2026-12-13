//// Builds the static site into `dist/`: posts from `blog/`, the home page,
//// the RSS feed, the sitemap and robots.txt, and `static/` copied as is.
//// Run from the package root with `gleam run -m site/build`.

import blogatto
import blogatto/config
import blogatto/config/feed/rss
import blogatto/config/post as post_config
import blogatto/config/robots
import blogatto/config/sitemap
import blogatto/error
import blogatto/post.{type Post}
import envoy
import gleam/io
import gleam/list
import gleam/result
import gleam/time/timestamp
import lustre/attribute
import lustre/element.{type Element}
import lustre/element/html
import lustre/server_component

/// Absolute URLs in the feed and sitemap use https://blog.$HUB_DOMAIN. The
/// hub's manager unit loads HUB_DOMAIN from /etc/hub.env; local builds without
/// it get local.localhost, the domain of the hub's `make run`.
fn site_url() -> String {
  "https://blog." <> result.unwrap(envoy.get("HUB_DOMAIN"), "local.localhost")
}

const title = "Blog"

pub fn main() -> Nil {
  let site_url = site_url()
  let cfg =
    config.new(site_url)
    |> config.output_dir("./dist")
    |> config.static_dir("./static")
    |> config.post(
      post_config.default()
      |> post_config.path("./blog")
      |> post_config.route_prefix("blog")
      |> post_config.template(post_page),
    )
    |> config.route("/", home)
    |> config.rss_feed(rss.new(title, site_url, title))
    |> config.sitemap(sitemap.new("/sitemap.xml"))
    |> config.robots(
      robots.new(site_url <> "/sitemap.xml")
      |> robots.robot(
        robots.Robot(
          user_agent: "*",
          allowed_routes: ["/"],
          disallowed_routes: [],
        ),
      ),
    )

  case blogatto.build(cfg) {
    Ok(Nil) -> io.println("Built dist/")
    Error(err) -> {
      io.println_error("Build failed: " <> error.describe_error(err))
      halt(1)
    }
  }
}

@external(erlang, "erlang", "halt")
fn halt(status: Int) -> Nil

fn home(posts: List(Post(Nil))) -> Element(Nil) {
  let posts = list.sort(posts, fn(a, b) { timestamp.compare(b.date, a.date) })
  page(title, [
    html.script(
      [
        attribute.type_("module"),
        attribute.src("/lustre/lustre-server-component.min.mjs"),
      ],
      "",
    ),
    html.h1([], [html.text(title)]),
    html.p([], [html.a([attribute.href("/cv.pdf")], [html.text("CV")])]),
    html.ul(
      [],
      list.map(posts, fn(p) {
        html.li([], [
          html.a([attribute.href("/blog/" <> p.slug <> "/")], [
            html.text(p.title),
          ]),
        ])
      }),
    ),
    html.h2([], [html.text("Live counter")]),
    server_component.element([server_component.route("/ws/counter")], []),
  ])
}

fn post_page(p: Post(Nil), _all: List(Post(Nil))) -> Element(Nil) {
  page(p.title, [
    html.nav([], [html.a([attribute.href("/")], [html.text("Home")])]),
    html.article([], [html.h1([], [html.text(p.title)]), ..p.contents]),
  ])
}

fn page(page_title: String, body: List(Element(Nil))) -> Element(Nil) {
  html.html([attribute.lang("en")], [
    html.head([], [
      html.meta([attribute.charset("utf-8")]),
      html.meta([
        attribute.name("viewport"),
        attribute.content("width=device-width, initial-scale=1"),
      ]),
      html.title([], page_title),
      html.link([
        attribute.rel("alternate"),
        attribute.type_("application/rss+xml"),
        attribute.href("/rss.xml"),
      ]),
    ]),
    html.body([], body),
  ])
}
