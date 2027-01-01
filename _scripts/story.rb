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
# The layout and design live in assets/story/, shared with the /story page,
# which does the same job on a phone.

Encoding.default_external = Encoding::UTF_8

require "base64"
require "fileutils"
require "optparse"
require "jekyll"
require "ferrum"

ROOT = File.expand_path("..", __dir__)
UPLOADS = File.join(ROOT, "content/_uploads")
MIME = {
  ".jpg" => "image/jpeg", ".jpeg" => "image/jpeg", ".png" => "image/png",
  ".gif" => "image/gif", ".webp" => "image/webp", ".avif" => "image/avif",
}.freeze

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
# Inline the images: a canvas can't export pictures loaded from file:// URLs.
body = body.gsub(%r{(?<=src=["'])/_uploads/([^"']+)}) do
  file = Jekyll::URL.unescape_path($1)
  "data:#{MIME.fetch(File.extname(file).downcase)};base64,#{Base64.strict_encode64(File.binread(File.join(UPLOADS, file)))}"
end

# Same fields as pages/story.json
story = {
  site: site.config["title"],
  host: site.config["url"].split("//").last,
  date: post.date.strftime("%A, %-d %b %Y"),
  title: (post.data["title"] if post.data["show_title"]),
  source: post.data["link"]&.split("//")&.last&.split("/")&.first&.delete_prefix("www."),
  html: body,
}

out = File.join(ROOT, "_stories", name[post])
FileUtils.mkdir_p(out)
FileUtils.rm_f(Dir.glob("*.png", base: out).map { |f| File.join(out, f) })

browser = Ferrum::Browser.new(
  timeout: 30,
  process_timeout: 30,
  browser_options: Process.uid.zero? ? { "no-sandbox" => nil } : {}
)
begin
  browser.content = "<!doctype html><html><body></body></html>"
  browser.add_style_tag(content: File.read(File.join(ROOT, "assets/story/story.css")))
  browser.add_script_tag(content: File.read(File.join(ROOT, "assets/story/story.js")))
  result = browser.evaluate(<<~JS, story, max_slides, timeout: 60)
    (async (post, max) => {
      const { slides, cut } = await makeStory(post, { max });
      const read = blob => new Promise(resolve => {
        const reader = new FileReader();
        reader.onload = () => resolve(reader.result.split(",")[1]);
        reader.readAsDataURL(blob);
      });
      return { cut, slides: await Promise.all(slides.map(read)) };
    })(arguments[0], arguments[1]).catch(e => ({ error: String(e) }))
  JS
ensure
  browser.quit
end
abort "Couldn't make the story: #{result["error"]}" if result["error"]
result["slides"].each_with_index { |png, i| File.binwrite(File.join(out, "#{i + 1}.png"), Base64.decode64(png)) }
count = result["slides"].size

url = site.config["url"] + post.url
puts "#{name[post]}: #{count} slide#{"s" if count != 1}#{", cut short (--max for more)" if result["cut"]}"
puts "Images: #{out.delete_prefix("#{ROOT}/")}/"
puts "Link:   #{url}"

if RUBY_PLATFORM.include?("darwin")
  IO.popen("pbcopy", "w") { |io| io << url }
  system("open", out)
end
