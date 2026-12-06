# Co-written with Claude
#
# {% include_cached file.html %} renders an include once per build and reuses
# the result on every page. Only use it for includes whose output doesn't
# depend on the page being rendered (no `page.*`, no include parameters).
# The sidebar in base.html is the main case: rendering it fresh for each of
# 1,200+ pages was most of the build's render time.

module Jekyll
  module Tags
    class IncludeCachedTag < IncludeTag
      def render(context)
        site = context.registers[:site]
        cache = site.instance_variable_get(:@include_cached) ||
                site.instance_variable_set(:@include_cached, {})
        key = render_variable(context) || @file
        cache.fetch(key) { cache[key] = super }
      end
    end
  end
end

Liquid::Template.register_tag("include_cached", Jekyll::Tags::IncludeCachedTag)

Jekyll::Hooks.register :site, :after_reset do |site|
  site.instance_variable_set(:@include_cached, {})
end
