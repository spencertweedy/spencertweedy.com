# Co-written with Claude
#
# Jekyll's {% link %} tag searches every file on the site each time it runs.
# Layouts call it a dozen-plus times per page, so cache what each path
# resolves to for the length of a build. Output and errors are unchanged:
# a path that doesn't exist still raises on first use.

module Jekyll
  module Tags
    class Link
      module BuildCache
        def render(context)
          site = context.registers[:site]
          relative_path = Liquid::Template.parse(@relative_path).render(context)
          cache = (site.instance_variable_get(:@link_tag_cache) || {})
          site.instance_variable_set(:@link_tag_cache, cache)
          cache.fetch(relative_path) { cache[relative_path] = super }
        end
      end
      prepend BuildCache
    end
  end
end

Jekyll::Hooks.register :site, :after_reset do |site|
  site.instance_variable_set(:@link_tag_cache, {})
end
