# Co-written with Claude
#
# Date archives for the wire collection. Wire posts live at
# /wire/:year/:month/:day/:title/, so this fills in the parent folders:
#
#   /wire/2024/          year:  months, with links to each day
#   /wire/2024/09/       month: every post that month, grouped by day
#   /wire/2024/09/02/    day:   that day's posts
#
# Each page links to the previous and next archive of the same kind, and to
# its parents. Rendering happens in _layouts/wire-archive.html.
#
# Templates link to these pages with the wire_archive_url filter, so the URL
# pattern lives only here:
#
#   {{ post.date | wire_archive_url }}            -> /wire/2024/09/02/
#   {{ post.date | wire_archive_url: "month" }}   -> /wire/2024/09/
#   {{ "2024" | wire_archive_url: "year" }}       -> /wire/2024/
#
# It takes a date, or a string like "2024-09-02" or "2024".

module WireArchives
  FORMATS = {
    "year"  => "%Y",
    "month" => "%Y/%m",
    "day"   => "%Y/%m/%d",
  }.freeze

  def self.url(date, type = "day")
    format = FORMATS.fetch(type.to_s) do
      raise ArgumentError, "wire_archive_url: unknown type #{type.inspect} (use year, month or day)"
    end
    "/wire/#{date.strftime(format)}/"
  end

  module Filters
    def wire_archive_url(input, type = "day")
      date =
        if input.respond_to?(:strftime) then input
        elsif input.to_s =~ /\A\d{4}\z/ then Date.new(input.to_i)
        else Date.parse(input.to_s)
        end
      WireArchives.url(date, type)
    end
  end
end

Liquid::Template.register_filter(WireArchives::Filters)

module Jekyll
  class WireArchiveGenerator < Generator
    safe true
    priority :low

    def generate(site)
      wire = site.collections["wire"]
      return unless wire && !wire.docs.empty?

      docs = wire.docs.sort_by { |d| [d.date, d.path] }

      by_year  = docs.group_by { |d| WireArchives.url(d.date, "year") }
      by_month = docs.group_by { |d| WireArchives.url(d.date, "month") }
      by_day   = docs.group_by { |d| WireArchives.url(d.date, "day") }

      add_pages(site, by_day, "day") do |posts|
        date = posts.first.date
        {
          "title"      => date.strftime("%a, %-d %b %Y"),
          "short"      => date.strftime("%-d %b %Y"),
          "wire_posts" => posts,
          "crumbs"     => crumbs(date, %w[year month]),
        }
      end

      add_pages(site, by_month, "month") do |posts|
        date = posts.first.date
        {
          "title"      => date.strftime("%B %Y"),
          "short"      => date.strftime("%b %Y"),
          "wire_posts" => posts,
          "crumbs"     => crumbs(date, %w[year]),
        }
      end

      add_pages(site, by_year, "year") do |posts|
        year = posts.first.date.strftime("%Y")
        months = posts.group_by { |d| WireArchives.url(d.date, "month") }.map do |m_url, m_posts|
          days = m_posts.group_by { |d| WireArchives.url(d.date, "day") }.map do |d_url, d_posts|
            { "label" => d_posts.first.date.strftime("%-d"), "url" => d_url, "count" => d_posts.size }
          end
          {
            "title" => m_posts.first.date.strftime("%B"),
            "url"   => m_url,
            "count" => m_posts.size,
            "days"  => days,
          }
        end
        {
          "title"       => year,
          "short"       => year,
          "wire_months" => months.reverse,
          "wire_count"  => posts.size,
          "crumbs"      => [],
        }
      end
    end

    private

    # groups: ordered hash of archive URL => posts, oldest first.
    def add_pages(site, groups, type)
      pages = groups.map do |url, posts|
        data = yield(posts)
        page = PageWithoutAFile.new(site, site.source, url.delete_prefix("/"), "index.html")
        page.data = data.merge(
          "layout"       => "wire-archive",
          "width"        => "constrained",
          "archive_type" => type,
        )
        page.content = ""
        page
      end

      pages.each_with_index do |page, i|
        older = i.positive? ? pages[i - 1] : nil
        newer = pages[i + 1]
        page.data["older"] = { "url" => older.url, "label" => older.data["short"] } if older
        page.data["newer"] = { "url" => newer.url, "label" => newer.data["short"] } if newer
      end

      site.pages.concat(pages)
    end

    def crumbs(date, levels)
      levels.map do |level|
        case level
        when "year"  then { "label" => date.strftime("%Y"), "url" => WireArchives.url(date, "year") }
        when "month" then { "label" => date.strftime("%B"), "url" => WireArchives.url(date, "month") }
        end
      end
    end
  end
end
