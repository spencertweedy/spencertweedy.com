# Co-written with Claude
#
# Turns a blog post into Instagram story images (1080 x 1920 PNGs).
#
#   npm run story                     the latest post
#   npm run story -- biofeedback      any post whose filename contains "biofeedback"
#   npm run story -- orfeo --max 5    allow up to 5 slides (default is 3)
#
# Images land in _stories/<post>/. On a Mac, the folder opens and the post's
# URL is copied to the clipboard, ready for Instagram's link sticker.
#
# Type is set as large as will fit. Posts too long for one slide continue on
# more; posts too long for --max slides end with a pointer to the blog.
# The design lives in story.html, next to this file.

Encoding.default_external = Encoding::UTF_8

require "cgi"
require "fileutils"
require "json"
require "optparse"
require "tmpdir"
require "jekyll"
require "ferrum"

ROOT = File.expand_path("..", __dir__)
UPLOADS = File.join(ROOT, "content/_uploads")

max_slides = 3
OptionParser.new do |o|
  o.banner = "Usage: npm run story -- [part of a post's filename] [--max SLIDES]"
  o.on("--max SLIDES", Integer, "Most slides to make (default 3)") { |n| max_slides = n }
end.parse!
abort "--max must be at least 1." if max_slides < 1
query = ARGV.first && File.basename(ARGV.first.dup.force_encoding("UTF-8"), ".md").unicode_normalize(:nfc).downcase

# Stand-ins for the site's {% picture %} and {% link %} tags: point straight at
# the original upload, and don't bother resolving links nobody can tap.
class StoryPicture < Liquid::Tag
  def initialize(tag, markup, tokens)
    super
    @file = markup.strip[/\A.*?\.(?:jpe?g|png|gif|webp|avif)\b/i]
  end

  def render(_context)
    path = File.join(UPLOADS, @file.to_s)
    abort "Can't find the image #{@file.inspect} in content/_uploads." unless File.file?(path)
    %(<img src="#{Jekyll::URL.escape_path("/_uploads/#{@file}")}">)
  end
end

class StoryLink < Liquid::Tag
  def render(_context) = "#"
end

# Read only the blog, without the site's plugins, so this starts quickly.
Jekyll.logger.log_level = :error
config = Jekyll.configuration("source" => ROOT, "quiet" => true, "disable_disk_cache" => true)
config["collections"] = config["collections"].slice("wire")
config["plugins"] = []
config["plugins_dir"] = "_no_plugins"
site = Jekyll::Site.new(config)
Liquid::Template.register_tag("picture", StoryPicture)
Liquid::Template.register_tag("link", StoryLink)
site.reset
Jekyll::CollectionReader.new(site).read

name = ->(doc) { File.basename(doc.path, ".md").unicode_normalize(:nfc) }
posts = site.collections["wire"].docs.sort_by { |d| [d.date, File.mtime(d.path)] }

if query
  matches = posts.select { |d| name[d].downcase == query }
  matches = posts.select { |d| name[d].downcase.include?(query) } if matches.empty?
  abort "No post matches #{query.inspect}." if matches.empty?
  if matches.size > 1
    abort "#{matches.size} posts match #{query.inspect}. Be more specific:\n" +
          matches.last(20).map { |d| "  #{name[d]}" }.join("\n")
  end
  post = matches.first
else
  post = posts.last
end

markdown = Liquid::Template.parse(post.content, error_mode: :strict).render!({ "site" => {}, "page" => {} })
body = site.find_converter_instance(Jekyll::Converters::Markdown).convert(markdown)
body = body.gsub(%r{(src=["'])/_uploads/}) { "#{$1}file://#{Jekyll::URL.escape_path(UPLOADS)}/" }

heading = +""
heading << "<h2>#{CGI.escapeHTML(post.data["title"].to_s)}</h2>" if post.data["show_title"]
if post.data["link"]
  domain = post.data["link"].split("//").last.split("/").first.delete_prefix("www.")
  heading << %(<p class="source">Link: <span>#{CGI.escapeHTML(domain)}</span></p>)
end

values = {
  "SITE_TITLE" => CGI.escapeHTML(site.config["title"]),
  "HOST" => site.config["url"].split("//").last,
  "DATE" => post.date.strftime("%A, %-d %b %Y"),
  "MAX_SLIDES" => max_slides.to_s,
  "BODY" => heading + body,
}
html = File.read(File.join(__dir__, "story.html")).gsub(/\[\[(\w+)\]\]/) { values.fetch($1) }

out = File.join(ROOT, "_stories", name[post])
FileUtils.mkdir_p(out)
FileUtils.rm_f(Dir.glob("*.png", base: out).map { |f| File.join(out, f) })

browser = Ferrum::Browser.new(
  window_size: [1080, 1920],
  timeout: 30,
  process_timeout: 30,
  browser_options: Process.uid.zero? ? { "no-sandbox" => nil } : {}
)
result = nil
begin
  Dir.mktmpdir do |tmp|
    page = File.join(tmp, "story.html")
    File.write(page, html)
    browser.go_to("file://#{page}")
    result = browser.evaluate("layOutStory().catch(e => ({ error: String(e) }))", timeout: 30)
    abort "Layout failed: #{result["error"]}" if result["error"]
    result["slides"].times do |i|
      browser.evaluate("showSlide(#{i})") # Chrome only paints what's in the window
      browser.screenshot(path: File.join(out, "#{i + 1}.png"), area: { x: 0, y: 0, width: 1080, height: 1920 })
    end
  end
ensure
  browser.quit
end

url = site.config["url"] + post.url
puts "#{name[post]}: #{result["slides"]} slide#{"s" if result["slides"] != 1}#{", cut short (--max for more)" if result["cut"]}"
puts "Images: #{out.delete_prefix("#{ROOT}/")}/"
puts "Link:   #{url}"

if RUBY_PLATFORM.include?("darwin")
  IO.popen("pbcopy", "w") { |io| io << url }
  system("open", out)
end
