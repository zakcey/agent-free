import urllib.request, re, json

# Try to get AI news from multiple Chinese sources
results = []

# Source 1: IT之家 mobile
try:
    url = 'https://m.ithome.com/'
    req = urllib.request.Request(url, headers={'User-Agent': 'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36'})
    resp = urllib.request.urlopen(req, timeout=10)
    html = resp.read().decode('utf-8', errors='replace')
    # Find news blocks
    blocks = re.findall(r'<li[^>]*>.*?<a[^>]*href="(/html/\d+\.htm)"[^>]*>(.*?)</a>.*?<span[^>]*>(.*?)</span>', html, re.DOTALL)
    print("=== IT之家 ===")
    for href, title, date in blocks[:15]:
        title = re.sub(r'<[^>]+>', '', title).strip()
        date = re.sub(r'<[^>]+>', '', date).strip()
        if title and len(title) > 5:
            print(f"{date} - {title}")
            print(f"  https://m.ithome.com{href}")
except Exception as e:
    print(f"IT之家 Error: {e}")

# Source 2: Try to use Bing API via www.bing.com
print("\n=== Trying Bing ===")
try:
    url = 'https://www.bing.com/news/search?q=AI+artificial+intelligence+2026&qft=interval%3d%226%22&form=YFNR'
    req = urllib.request.Request(url, headers={'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36'})
    resp = urllib.request.urlopen(req, timeout=10)
    print(f"Bing status: {resp.status}")
except Exception as e:
    print(f"Bing Error: {e}")
