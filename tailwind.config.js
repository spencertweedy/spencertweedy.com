module.exports = {
  content: [
    './_includes/**/*.html',
    './_layouts/**/*.html',
    './content/**/*.{html,md}',
    './pages/**/*.{html,md}', // one level deep
  ],
  safelist: ['footnotes'],
  theme: {
    extend: {
      fontFamily: {
        sans: ['sans-serif'],
        mono: ['ISO','monospace'],
      },
      colors: {
        'obs-green': 'hsl(87, 47%, 52%)',
        'buchla-blue': '#3D7FF2',
        'buchla-orange': '#FF542E',
        'buchla-yellow': '#FFD84D',
        'buchla-green': '#39A362',
        'buchla-red': '#E63B2C',
      },
    }
  }
}