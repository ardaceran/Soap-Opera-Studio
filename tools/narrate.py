"""Speaks tools/narration.json with Cloudflare Workers AI (the voice the app uses)
and writes one MP3 per line into narration/. Used for the demo video's voice-over.

    CLOUDFLARE_ACCOUNT_ID=... CLOUDFLARE_API_TOKEN=... python tools/narrate.py
"""
import json
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "worker"))
from sos_worker import media  # noqa: E402

spec = json.loads((Path(__file__).parent / "narration.json").read_text())
missing = [k for k in ("CLOUDFLARE_ACCOUNT_ID", "CLOUDFLARE_API_TOKEN") if not os.environ.get(k)]
if missing:
    # "::error::" lines show up as annotations on the run.
    print(f"::error::Missing secrets: {', '.join(missing)} (Settings -> Secrets and variables -> Actions)")
    sys.exit(1)
voice = media.CloudflareVoice(os.environ["CLOUDFLARE_ACCOUNT_ID"], os.environ["CLOUDFLARE_API_TOKEN"],
                              os.environ.get("CLOUDFLARE_VOICE_MODEL", "@cf/deepgram/aura-1"), 0.0)
out = Path("narration")
out.mkdir(exist_ok=True)
for name, text in spec["lines"].items():
    try:
        mp3, _ = voice.speak(text, spec.get("voice", "athena"))
    except Exception as e:  # noqa: BLE001
        print(f"::error::{name}: {str(e)[:300]}")
        sys.exit(1)
    (out / f"{name}.mp3").write_bytes(mp3)
    print(name, len(mp3), "bytes")
