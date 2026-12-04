p = 'landing/index.html'
s = open(p, encoding='utf-8').read()
s = s.replace('  <script src="script.js"></script>\n  <script src="script.js"></script>', '  <script src="script.js"></script>')
open(p, 'w', encoding='utf-8').write(s)
print('done')
