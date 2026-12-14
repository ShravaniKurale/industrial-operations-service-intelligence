"""Find which Gemini model works on YOUR free API key (run this once)."""
import os
import time
from pathlib import Path

from dotenv import load_dotenv
from google import genai
from google.genai import types

ROOT = Path(__file__).resolve().parent.parent
load_dotenv(ROOT / ".env")

key = os.getenv("GEMINI_API_KEY")
if not key or key == "paste_your_key_here":
    raise SystemExit("STOP: no real GEMINI_API_KEY found in .env")

client = genai.Client(api_key=key)

# 1) Which text models can this key see?
skip = ("image", "tts", "live", "audio", "robotics", "computer", "embedding")
print("Flash models your key can see:")
try:
    seen = []
    for m in client.models.list():
        actions = getattr(m, "supported_actions", None) or []
        name = (m.name or "").replace("models/", "")
        if "generateContent" in actions and "flash" in name and not any(s in name for s in skip):
            seen.append(name)
    for n in sorted(seen):
        print("  ", n)
except Exception as e:
    print("  (could not list models)", type(e).__name__, str(e)[:140])

# 2) Try each candidate with one tiny request
default = "gemini-3.5-flash-lite,gemini-3.1-flash-lite,gemini-3.5-flash,gemini-flash-latest"
candidates = [x.strip() for x in os.getenv("GEMINI_MODELS", default).split(",") if x.strip()]
print("\nTesting candidates:")
working = []
for model in candidates:
    try:
        r = client.models.generate_content(
            model=model,
            contents="Reply with exactly one word: READY",
            config=types.GenerateContentConfig(temperature=0.0),
        )
        print(f"  WORKS   {model} -> {(r.text or '').strip()[:30]}")
        working.append(model)
    except Exception as e:
        print(f"  FAILED  {model} -> {type(e).__name__}: {str(e)[:140]}")
    time.sleep(3)

print("\nWorking models:", working if working else "NONE")