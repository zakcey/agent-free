import urllib.request, re

req = urllib.request.Request('https://news.cctv.com/', headers={'User-Agent': 'Mozilla/5.0'})
resp = urllib.request.urlopen(req, timeout=10)
html = resp.read().decode('utf-8', errors='replace')

# Search for AI-related content
ai_lines = []
for line in html.split('\n'):
    if re.search(r'(AI|人工智能|大模型|ChatGPT|OpenAI|DeepSeek|GPT|LLM)', line, re.IGNORECASE):
        ai_lines.append(line.strip()[:300])

if ai_lines:
    for l in ai_lines[:30]:
        print(l)
else:
    print('No AI-related content found on CCTV homepage')

# Also look for general news titles with dates
titles = re.findall(r'title="([^"]{10,100})"', html)
for t in titles[:20]:
    print(f'  - {t}')
