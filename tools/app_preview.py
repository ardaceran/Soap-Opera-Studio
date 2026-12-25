"""Phone-size screenshots of the web build: intro, paywall, sign-up, home, a series. Flutter draws on a canvas, so buttons are found through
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
    shot(page, "01_intro_write", 12000)
    # Turn on Flutter's accessibility tree (its button sits off-screen).
    page.evaluate("document.querySelector('flt-semantics-placeholder')?.click()")
    page.wait_for_timeout(800)
    tap(page, "Next")
    shot(page, "02_intro_film", 4000)
    tap(page, "Next")
    page.wait_for_timeout(1500)
    tap(page, "Jack asks for five minutes alone")
    shot(page, "02b_intro_vote", 1500)
    tap(page, "Start watching")
    shot(page, "02c_paywall")
    tap(page, "Start yearly membership")
    shot(page, "02d_signup")
    tap(page, "Look around as a guest")
    shot(page, "03_home", 7000)
    page.mouse.wheel(0, 500)
    shot(page, "04_home_scrolled", 2500)
    page.mouse.wheel(0, -500)
    page.wait_for_timeout(1000)
    page.mouse.click(195, 420)  # first series poster
    shot(page, "05_series", 6000)
    page.mouse.wheel(0, 600)
    shot(page, "06_series_episodes", 2500)
    page.mouse.click(195, 640)  # an episode, as a guest: asks for an account
    shot(page, "07_guest_episode", 4000)

    # The same pages in a computer window.
    page = b.new_page(viewport={"width": 1440, "height": 860})
    page.goto(url, wait_until="networkidle", timeout=120000)
    shot(page, "pc1_intro", 12000)
    page.evaluate("document.querySelector('flt-semantics-placeholder')?.click()")
    page.wait_for_timeout(800)
    tap(page, "Next")
    shot(page, "pc2_film", 4000)
    tap(page, "Next")
    shot(page, "pc3_vote")
    tap(page, "Start watching")
    shot(page, "pc4_paywall")
    tap(page, "Start with 2 episodes free")
    page.wait_for_timeout(2000)
    tap(page, "Look around as a guest")
    shot(page, "pc5_home", 7000)
    tap(page, "Create")
    shot(page, "pc6_create", 2500)
    page.mouse.click(1010, 678)  # role of the second character
    page.wait_for_timeout(1200)
    page.mouse.click(980, 778)  # Write your own
    page.wait_for_timeout(1000)
    page.keyboard.type("Charming, but hiding something")
    shot(page, "pc6b_own_role", 1500)
    tap(page, "Watch")
    page.wait_for_timeout(1500)
    page.mouse.click(420, 480)  # first series
    shot(page, "pc7_series", 6000)
    b.close()
