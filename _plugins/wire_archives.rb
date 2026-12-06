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

module Jekyll
  class WireArchiveGenerator < Generator
    safe true
    priority :low

    def generate(site)
      wire = site.collections["wire"]
      return unless wire && !wire.docs.empty?

      docs = wire.docs.sort_by { |d| [d.date, d.path] }

      by_year  = docs.group_by { |d| d.date.strftime("%Y") }
      by_month = docs.group_by { |d| d.date.strftime("%Y/%m") }
      by_day   = docs.group_by { |d| d.date.strftime("%Y/%m/%d") }

      add_pages(site, by_day, "day") do |key, posts|
        date = posts.first.date
        {
          "title"      => date.strftime("%a, %-d %b %Y"),
          "short"      => date.strftime("%-d %b %Y"),
          "wire_posts" => posts,
          "crumbs"     => crumbs(date, %w[year month]),
        }
      end

      add_pages(site, by_month, "month") do |key, posts|
        date = posts.first.date
        {
          "title"      => date.strftime("%B %Y"),
          "short"      => date.strftime("%b %Y"),
          "wire_posts" => posts,
          "crumbs"     => crumbs(date, %w[year]),
        }
      end

      add_pages(site, by_year, "year") do |key, posts|
        months = posts.group_by { |d| d.date.strftime("%Y/%m") }.map do |m_key, m_posts|
          days = m_posts.group_by { |d| d.date.strftime("%Y/%m/%d") }.map do |d_key, d_posts|
            { "label" => d_posts.first.date.strftime("%-d"), "url" => "/wire/#{d_key}/", "count" => d_posts.size }
          end
          {
            "title" => m_posts.first.date.strftime("%B"),
            "url"   => "/wire/#{m_key}/",
            "count" => m_posts.size,
            "days"  => days,
          }
        end
        {
          "title"       => key,
          "short"       => key,
          "wire_months" => months.reverse,
          "wire_count"  => posts.size,
          "crumbs"      => [],
        }
      end
    end

    private

    # groups: ordered hash of "YYYY[/MM[/DD]]" => posts, oldest first.
    def add_pages(site, groups, type)
      keys = groups.keys
      pages = keys.map do |key|
        data = yield(key, groups[key])
        page = PageWithoutAFile.new(site, site.source, "wire/#{key}", "index.html")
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
        when "year"  then { "label" => date.strftime("%Y"), "url" => "/wire/#{date.strftime('%Y')}/" }
        when "month" then { "label" => date.strftime("%B"), "url" => "/wire/#{date.strftime('%Y/%m')}/" }
        end
      end
    end
  end
end
