// Co-written with Claude
//
// Turns a blog post into Instagram story images (1080 x 1920). Used by the
// /story page on phones and by `npm run story` (_scripts/story.rb) on a Mac.
//
//   const { slides, cut } = await makeStory(post, { max: 3 })
//
// `post` is { site, host, date, title, source, html }; title and source are
// optional. `slides` is a list of PNG Blobs. `cut` is true if the post needed
// more than `max` slides.
//
// The browser lays the slides out offscreen using story.css, and then paint()
// copies what it finds onto a canvas, since Safari can't screenshot a page.

const WIDTH = 1080, HEIGHT = 1920;
const LARGEST = 84, SMALLEST = 46; // type size, in px
const DRUM = new Path2D('M109.3 31.7c-1-1-2.6-1-3.5 0L92.5 45c-7.5-2.5-17-4-27.5-4-25.7 0-45 8.6-45 20v30.2c.2 11.3 19.5 19.8 45 19.8s44.8-8.5 45-19.8V61c0-5.6-4.7-10.5-12.4-14.1l11.7-11.7c.9-.9.9-2.5 0-3.5-1-.9.9 1 0 0ZM25 91.1l1.5-10.5 4.6 18.1c-3.8-2.4-6-5-6.1-7.6Zm5-17.3c4 2.2 9 3.9 14.7 5.1l-9 17.4L30 73.8Zm8.5 28.2 10-19.5 12.3 23.4c-8.8-.3-16.4-1.8-22.3-3.9ZM53 80.3c3.8.4 7.8.7 12 .7s8.2-.2 12-.7l-12 22.8-12-22.8Zm16.2 25.6 12.3-23.4 10 19.5c-5.9 2.1-13.5 3.6-22.3 3.9ZM85.3 79c5.8-1.2 10.8-3 14.7-5.1l-5.8 22.5L85.3 79Zm13.5 19.7 4.6-18.1 1.6 10.5c-.1 2.6-2.3 5.2-6.2 7.6ZM105 61c0 7.1-16.4 15-40 15s-40-7.9-40-15 16.4-15 40-15c9.1 0 17 1.2 23.5 3L78.2 59.2c-2.3 2.3 1.3 5.8 3.5 3.5l12-12c7.2 3 11.3 6.7 11.3 10.3ZM56.8 35.9c3.1.9 4.5-3.9 1.4-4.8l-35-10c-3.1-.9-4.5 3.9-1.4 4.8l35 10Z');

async function makeStory(post, { max = 3 } = {}) {
	const stage = document.createElement('div');
	stage.setAttribute('aria-hidden', 'true');
	stage.style.cssText = `position: fixed; top: 0; left: -${WIDTH * 2}px; width: ${WIDTH}px; visibility: hidden; pointer-events: none`;
	document.body.append(stage);
	try {
		const blocks = readPost(post);
		await loadImages(blocks);

		// Fewest slides possible, then the largest type that doesn't add one.
		const fewest = fill(post, stage, blocks, SMALLEST, Infinity).length;
		const cut = fewest > max;
		let slides;
		if (cut) {
			slides = fill(post, stage, blocks, SMALLEST, max);
		} else {
			for (let size = LARGEST; size >= SMALLEST; size -= 2) {
				slides = fill(post, stage, blocks, size, Infinity);
				if (slides.length <= fewest) break;
			}
		}
		if (slides.length > 1) {
			slides.forEach((s, i) => s.querySelector('.count').textContent = `${i + 1}/${slides.length}`);
		}

		// One canvas, reused: phones are stingy with canvas memory.
		const canvas = document.createElement('canvas');
		canvas.width = WIDTH;
		canvas.height = HEIGHT;
		const images = [];
		for (const slide of slides) {
			await Promise.all([...slide.querySelectorAll('img')].map(img => img.decode()));
			paint(slide, canvas.getContext('2d'));
			images.push(await new Promise((resolve, reject) =>
				canvas.toBlob(blob => blob ? resolve(blob) : reject(new Error('Could not make the image')), 'image/png')));
		}
		canvas.width = canvas.height = 0;
		return { slides: images, cut };
	} finally {
		stage.remove();
	}
}

function makeSlide({ site, host, date }) {
	const slide = document.createElement('section');
	slide.className = 'slide';
	slide.innerHTML = '<header><i></i><span></span></header><time></time><div class="text"></div><footer><span></span><span class="count"></span></footer>';
	slide.querySelector('header span').textContent = site;
	slide.querySelector('time').textContent = date;
	slide.querySelector('footer span').textContent = host;
	return slide;
}

// The post as a flat list of blocks, minus what can't work in a picture.
function readPost({ title, source, html }) {
	const template = document.createElement('template');
	template.innerHTML = html;
	const post = template.content;
	post.querySelectorAll('.footnotes, sup[id^="fnref"], iframe, script, style, video, audio').forEach(el => el.remove());
	if (source) {
		const p = document.createElement('p');
		p.className = 'source';
		p.innerHTML = 'Link: <a></a>';
		p.querySelector('a').textContent = source;
		post.prepend(p);
	}
	if (title) {
		const h2 = document.createElement('h2');
		h2.textContent = title;
		post.prepend(h2);
	}
	return [...post.children].flatMap(el => {
		if (!el.matches('ul, ol')) return el.textContent.trim() || el.matches('hr, img') || el.querySelector('img') ? [el] : [];
		// One list per item, so lists can break across slides.
		return [...el.children].map((li, i) => {
			const list = el.cloneNode(false);
			list.className = 'item';
			if (el.matches('ol')) list.start = el.start + i;
			list.append(li);
			return list;
		});
	});
}

// Slides are measured as they fill, so images need their sizes first.
async function loadImages(blocks) {
	const images = blocks.flatMap(b => b.matches('img') ? [b] : [...b.querySelectorAll('img')]);
	await Promise.all(images.map(async img => {
		// Use the largest version on offer.
		const versions = (img.getAttribute('srcset') || '').split(/,\s+/).filter(Boolean).map(v => v.trim().split(/\s+/));
		versions.sort((a, b) => parseFloat(b[1]) - parseFloat(a[1]));
		const src = versions[0]?.[0] || img.getAttribute('src');
		for (const name of ['srcset', 'sizes', 'loading']) img.removeAttribute(name);
		const probe = new Image();
		if (!src.startsWith('data:')) img.crossOrigin = probe.crossOrigin = 'anonymous';
		img.src = probe.src = src;
		await probe.decode().catch(() => { throw new Error(`Could not load ${src.slice(0, 200)}`) });
		const scale = Math.min(1, 912 / probe.naturalWidth, 760 / probe.naturalHeight);
		img.width = probe.naturalWidth * scale;
		img.height = probe.naturalHeight * scale;
	}));
}

function fill(post, stage, blocks, size, limit) {
	stage.replaceChildren();
	const slides = [];
	const queue = blocks.map(b => b.cloneNode(true));
	let text, more;

	const addSlide = () => {
		const slide = makeSlide(post);
		stage.append(slide);
		slides.push(slide);
		text = slide.querySelector('.text');
		text.style.fontSize = `${size}px`;
		more = null;
		if (slides.length === limit) {
			more = document.createElement('p');
			more.className = 'more';
			more.textContent = 'Continued on the blog →';
			text.append(more);
		}
	};
	const add = block => more ? more.before(block) : text.append(block);
	const last = () => more ? more.previousElementSibling : text.lastElementChild;
	const fits = () => text.scrollHeight <= text.clientHeight && text.scrollWidth <= text.clientWidth;

	addSlide();
	while (queue.length) {
		const block = queue.shift();
		if (block.matches('hr') && !last()) continue;
		add(block);
		if (fits()) continue;

		block.remove();
		const empty = !last();
		const rest = split(block, add, fits, empty);
		if (rest) queue.unshift(rest);
		else if (!empty) queue.unshift(block);
		else { add(block); if (!queue.length) break; } // unsplittable and alone: let it be

		// Don't strand a heading or a divider at the bottom of a slide.
		while (last()?.matches('h1, h2, h3, h4, h5, h6, .source, hr') && last().previousElementSibling) {
			const stray = last();
			stray.remove();
			if (!stray.matches('hr')) queue.unshift(stray);
		}
		if (slides.length === limit) break;
		addSlide();
	}
	return slides;
}

// Put as much of a block as fits on this slide, and return the remainder.
// Breaks between sentences, or between words if a sentence fills a slide.
function split(block, add, fits, allowWords) {
	for (const pattern of allowWords ? [/[.!?…]+[”’"')\]]*\s+/g, /\s+/g] : [/[.!?…]+[”’"')\]]*\s+/g]) {
		const text = block.textContent;
		const breaks = [...text.matchAll(pattern)].map(m => m.index + m[0].length).filter(i => i < text.trimEnd().length);
		let low = 0, high = breaks.length, best = null;
		while (low < high) {
			const middle = (low + high) >> 1;
			const parts = cutAt(block, breaks[middle]);
			add(parts[0]);
			if (fits()) { best = parts; low = middle + 1; } else high = middle;
			parts[0].remove();
		}
		if (best) {
			add(best[0]);
			best[1].querySelector('li')?.classList.add('continued');
			return best[1];
		}
	}
	return null;
}

function cutAt(block, offset) {
	const head = block.cloneNode(true);
	const walker = document.createTreeWalker(head, NodeFilter.SHOW_TEXT);
	let node;
	while ((node = walker.nextNode()) && offset > node.length) offset -= node.length;
	const range = document.createRange();
	range.setStart(node, offset);
	range.setEnd(head, head.childNodes.length);
	const tail = head.cloneNode(false);
	tail.append(range.extractContents());
	return [head, tail];
}

function paint(slide, ctx) {
	const origin = slide.getBoundingClientRect();
	const box = el => {
		const r = el.getBoundingClientRect();
		return { x: r.left - origin.left, y: r.top - origin.top, w: r.width, h: r.height };
	};
	ctx.globalAlpha = 1;
	ctx.fillStyle = '#fff';
	ctx.fillRect(0, 0, WIDTH, HEIGHT);

	// Masthead
	const bar = box(slide.querySelector('header'));
	ctx.fillStyle = '#facc15';
	ctx.fillRect(bar.x, bar.y, bar.w, bar.h);
	dottedBorder(ctx, bar);
	const drum = box(slide.querySelector('header i'));
	ctx.save();
	ctx.translate(drum.x, drum.y);
	ctx.scale(drum.w / 130, drum.h / 130);
	ctx.fillStyle = '#000';
	ctx.fill(DRUM);
	ctx.restore();

	for (const img of slide.querySelectorAll('img')) {
		const b = box(img), r = Math.min(40, b.w / 2, b.h / 2);
		ctx.save();
		ctx.beginPath();
		ctx.moveTo(b.x + r, b.y);
		ctx.arcTo(b.x + b.w, b.y, b.x + b.w, b.y + b.h, r);
		ctx.arcTo(b.x + b.w, b.y + b.h, b.x, b.y + b.h, r);
		ctx.arcTo(b.x, b.y + b.h, b.x, b.y, r);
		ctx.arcTo(b.x, b.y, b.x + b.w, b.y, r);
		ctx.clip();
		ctx.imageSmoothingQuality = 'high';
		ctx.drawImage(img, b.x, b.y, b.w, b.h);
		ctx.restore();
	}
	for (const quote of slide.querySelectorAll('blockquote')) {
		const b = box(quote);
		ctx.fillStyle = '#000';
		ctx.fillRect(b.x, b.y, 5, b.h);
	}
	for (const rule of slide.querySelectorAll('hr')) {
		const b = box(rule);
		ctx.fillStyle = 'rgb(0 0 0 / 0.2)';
		for (let x = 0; x < b.w; x += 15) ctx.fillRect(b.x + x, b.y, Math.min(10, b.w - x), 5);
	}

	const lines = textLines(slide, origin);
	for (const li of slide.querySelectorAll('li:not(.continued)')) {
		const first = lines.find(line => li.contains(line.node));
		if (first) marker(ctx, li, first, box(li).x);
	}
	for (const line of lines) {
		ctx.font = line.font;
		ctx.globalAlpha = line.alpha;
		ctx.fillStyle = '#000';
		if (line.link) {
			// Underline, then erase around descenders so letters stay clear of it.
			ctx.fillRect(line.x, line.baseline + line.size * .14, line.w, Math.max(2, line.size * .06));
			ctx.strokeStyle = '#fff';
			ctx.lineWidth = line.size * .16;
			ctx.lineJoin = 'round';
			ctx.strokeText(line.text, line.x, line.baseline);
		}
	}
	// Text goes last, so no erasing touches a neighbor.
	for (const line of lines) {
		ctx.font = line.font;
		ctx.globalAlpha = line.alpha;
		ctx.fillText(line.text, line.x, line.baseline);
	}
	ctx.globalAlpha = 1;
}

// Every piece of text as the browser broke it into lines, and where it sits.
function textLines(slide, origin) {
	const ctx = document.createElement('canvas').getContext('2d');
	const range = document.createRange();
	const walker = document.createTreeWalker(slide, NodeFilter.SHOW_TEXT);
	const lines = [];
	let node;
	while ((node = walker.nextNode())) {
		if (!node.data.trim()) continue;
		const el = node.parentElement, style = getComputedStyle(el);
		const size = parseFloat(style.fontSize);
		const font = `${style.fontStyle} ${style.fontWeight} ${size}px ${style.fontFamily}`;
		ctx.font = font;
		const metrics = ctx.measureText('x');
		const ascent = metrics.fontBoundingBoxAscent, descent = metrics.fontBoundingBoxDescent;
		const pre = style.whiteSpace.startsWith('pre');

		let run = null;
		const finish = () => {
			if (!run) return;
			range.setStart(node, run.start);
			range.setEnd(node, run.end);
			const text = range.toString();
			lines.push({
				node, font, size, x: run.left - origin.left, w: run.right - run.left,
				text: pre ? text : text.replace(/[ \t\n]+/g, ' '),
				baseline: run.top - origin.top + (run.height - ascent - descent) / 2 + ascent,
				link: !!el.closest('a'),
				alpha: el.closest('figcaption') ? .5 : 1,
			});
			run = null;
		};
		let i = 0;
		for (const char of node.data) {
			const start = i;
			i += char.length;
			if (/[ \t\n]/.test(char)) continue;
			range.setStart(node, start);
			range.setEnd(node, i);
			const r = range.getBoundingClientRect();
			if (!r.width && run) { run.end = i; continue; } // joins the character before it
			if (run && Math.abs(r.top - run.top) > size / 2) finish();
			if (!run) run = { start, left: r.left, top: r.top, height: r.height };
			run.end = i;
			run.right = r.right;
		}
		finish();
	}
	return lines;
}

function marker(ctx, li, line, left) {
	ctx.fillStyle = '#000';
	if (li.parentElement.matches('ol')) {
		const number = li.parentElement.start + [...li.parentElement.children].indexOf(li);
		ctx.font = line.font;
		ctx.textAlign = 'right';
		ctx.fillText(`${number}.`, left - line.size * .3, line.baseline);
		ctx.textAlign = 'left';
	} else {
		const side = line.size * .28;
		ctx.fillRect(left - line.size * .68, line.baseline - line.size * .22 - side / 2, side, side);
	}
}

function dottedBorder(ctx, { x, y, w, h }) {
	const dot = 5, step = 10;
	ctx.fillStyle = '#000';
	const row = (length, place) => {
		const count = Math.round((length - dot) / step);
		for (let i = 0; i <= count; i++) {
			const [dx, dy] = place(i * (length - dot) / count);
			ctx.fillRect(x + dx, y + dy, dot, dot);
		}
	};
	row(w, d => [d, 0]);
	row(w, d => [d, h - dot]);
	row(h, d => [0, d]);
	row(h, d => [w - dot, d]);
}
