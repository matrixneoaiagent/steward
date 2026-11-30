#!/usr/bin/env python3
import os
import sys
from playwright.sync_api import sync_playwright

def main():
    base_url = sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:8888"
    ns = sys.argv[2] if len(sys.argv) > 2 else "g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5"
    out_dir = sys.argv[3] if len(sys.argv) > 3 else "docs/shots"
    os.makedirs(out_dir, exist_ok=True)

    pages = [
        ("01_dashboard.png", f"{base_url}/r/{ns}/steward"),
        ("02_vault.png", f"{base_url}/r/{ns}/steward:vault/1"),
        ("03_mandate.png", f"{base_url}/r/{ns}/steward:vault/1/mandate/1"),
        ("04_escrow.png", f"{base_url}/r/{ns}/steward:escrow/1"),
        ("05_audit.png", f"{base_url}/r/{ns}/steward:audit"),
        ("06_agent.png", f"{base_url}/r/{ns}/steward_agent"),
    ]

    with sync_playwright() as p:
        launch_kwargs = {"headless": True}
        chromium_bin = os.environ.get("CHROMIUM_BIN", "/home/kozak/.local/bin/chromium")
        if os.path.exists(chromium_bin):
            launch_kwargs["executable_path"] = chromium_bin
        browser = p.chromium.launch(**launch_kwargs)
        context = browser.new_context(viewport={"width": 1440, "height": 960})
        page = context.new_page()
        for fname, url in pages:
            resp = page.goto(url, wait_until="networkidle", timeout=30000)
            status = resp.status if resp else 0
            if status >= 400:
                raise RuntimeError(f"HTTP {status} loading {url}")
            page.wait_for_timeout(400)
            dest = os.path.join(out_dir, fname)
            page.screenshot(path=dest, full_page=True)
            print(f"Saved {dest} (HTTP {status}) <- {url}")
        browser.close()

if __name__ == "__main__":
    main()
