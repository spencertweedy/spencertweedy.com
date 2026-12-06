# spencertweedy.com

## Why Is This Repository Public?

For fun! I want to let any curious people see how my website works. If you have questions, please feel free to email me.

## How It Works

*As of December 6, 2026*

The site uses a static site generator, [Jekyll](https://jekyllrb.com/), to turn these source files into a website.

Jekyll takes each file from 'pages', populates it with content from 'content', and wraps it with HTML defined by '\_layouts'. Static assets like CSS, fonts, and images are stored in 'assets', with the exception of post images, which are stored in the '\_uploads' directory in 'content' (so that Jekyll and Netlify CMS can treat it as a 'collection'). [PostCSS](https://postcss.org) processes stylesheets from 'assets > stylesheets > postcss_source' and places them in 'postcss_dist' so that Jekyll can ingest them. I use the [Tailwind CSS](https://tailwindcss.com) plugin for PostCSS.

Jekyll uses a templating language called [Liquid](https://shopify.github.io/liquid/), so even if a file’s extension is HTML or MD (for Markdown), it may still contain special Liquid tags.

[Netlify](https://www.netlify.com/) watches this GitHub repository and automatically builds the site when there are new commits. Certain files, like 'netlify.toml' and '\_redirects' tell Netlify how to build the site.

As of December 2026, my website is compatible with Dave Winer's Markdown browser, [BonBon](https://github.com/scripting/bonBon). The `markdown_mirror` Jekyll plugin writes a Markdown copy of every post and page next to its HTML version, and a table of contents in OPML format. A Netlify edge function routes requests with `text/markdown` headers to the proper files.

I use self-hosted [Plausible](https://plausible.io) to log anonymous, basic traffic data and no third party can access it.

## Copyright/license

I reserve all rights to the site and its contents. But the way its built is as free as the wind.
