p = 'landing/style.css'
s = open(p, encoding='utf-8').read()

old_body = "body{font-family:'Inter',system-ui,-apple-system,sans-serif;color:var(--text);background:#0f172a url('img/hero_manager.jpg') center/cover fixed no-repeat;line-height:1.6;min-height:100vh}"
new_body = "body{font-family:'Inter',system-ui,-apple-system,sans-serif;color:var(--text);background:linear-gradient(rgba(255,255,255,0.25),rgba(255,255,255,0.25)),url('img/hero_manager.jpg') center/cover fixed no-repeat;line-height:1.6;min-height:100vh}"
assert old_body in s, 'body rule not found'
s = s.replace(old_body, new_body)

old_h1 = ".hero h1{font-size:44px;font-weight:800;line-height:1.15;letter-spacing:-.5px;margin-bottom:20px;text-shadow:0 2px 12px rgba(255,255,255,.8)}"
new_h1 = ".hero h1{font-size:44px;font-weight:800;line-height:1.15;letter-spacing:-.5px;margin-bottom:20px;text-shadow:0 2px 16px rgba(255,255,255,1),0 0 4px rgba(255,255,255,.6)}"
if old_h1 in s:
    s = s.replace(old_h1, new_h1)

old_media = "@media(max-width:600px){\n  .features-grid,.pricing-grid{grid-template-columns:1fr}\n  .hero-stats{gap:24px}\n}"
new_media = "@media(max-width:600px){\n  .features-grid,.pricing-grid{grid-template-columns:1fr}\n  .hero-stats{gap:16px;flex-wrap:wrap}\n  .hero h1{font-size:26px}\n  .hero p{font-size:15px}\n  h2{font-size:26px}\n  .invoice-card{width:180px;right:8px;bottom:-12px}\n  .hero-inner{gap:30px}\n  .plan{padding:20px}\n  section{padding:50px 0}\n}"
if old_media in s:
    s = s.replace(old_media, new_media)

open(p, 'w', encoding='utf-8').write(s)
print('done')
"