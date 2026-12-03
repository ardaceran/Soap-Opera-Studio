"""Phone-size screenshots of the web build: login, home, a series, its episodes,
the vote sheet. Flutter draws on a canvas, so buttons are found through
Flutter's accessibility tree (turned on first) or tapped by position.

    python tools/app_preview.py <app url> <out dir>
"""
import sys
from pathlib import Path
from playwright.sync_api import sync_playwright

url, out = sys.argv[1], Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)


def shot(page, name, wait=3000):
    page.wait_for_timeout(wait)
    page.screenshot(path=str(out / f"{name}.png"))
    print("saved", name)


def tap(page, text):
    for how in (lambda: page.get_by_role("button", name=text).first,
                lambda: page.get_by_text(text).first):
        try:
            how().click(timeout=6000)
            return True
        except Exception:
            pass
    print("could not tap", text)
    return False


with sync_playwright() as p:
    b = p.chromium.launch()
    page = b.new_page(viewport={"width": 390, "height": 844}, device_scale_factor=2)
    page.on("console", lambda m: print("console:", m.text[:200]) if m.type == "error" else None)
    page.goto(url, wait_until="networkidle", timeout=120000)
    shot(page, "01_login", 8000)
    page.mouse.wheel(0, 600)
    shot(page, "02_login_form", 1500)
    page.mouse.wheel(0, -600)
    # Turn on Flutter's accessibility tree (its button sits off-screen).
    page.evaluate("document.querySelector('flt-semantics-placeholder')?.click()")
    page.wait_for_timeout(800)
    tap(page, "Watch as a guest")
    shot(page, "03_home", 7000)
    page.mouse.wheel(0, 500)
    shot(page, "04_home_scrolled", 2500)
    page.mouse.wheel(0, -500)
    page.wait_for_timeout(1000)
    page.mouse.click(195, 420)  # first series poster
    shot(page, "05_series", 6000)
    page.mouse.wheel(0, 600)
    shot(page, "06_series_episodes", 2500)
    b.close()
