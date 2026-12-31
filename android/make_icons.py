from PIL import Image
im = Image.open(r"C:\Users\CZ2026\WorkBuddy\2026-11-25-15-47-30\礼来我往-图标.png")
im.resize((48,48), Image.LANCZOS).save(r"C:\Users\CZ2026\WorkBuddy\2026-11-25-15-47-30\ledger-apk\app\res\mipmap-mdpi\ic_launcher.png")
im.resize((72,72), Image.LANCZOS).save(r"C:\Users\CZ2026\WorkBuddy\2026-11-25-15-47-30\ledger-apk\app\res\mipmap-hdpi\ic_launcher.png")
im.resize((96,96), Image.LANCZOS).save(r"C:\Users\CZ2026\WorkBuddy\2026-11-25-15-47-30\ledger-apk\app\res\mipmap-xhdpi\ic_launcher.png")
im.resize((144,144), Image.LANCZOS).save(r"C:\Users\CZ2026\WorkBuddy\2026-11-25-15-47-30\ledger-apk\app\res\mipmap-xxhdpi\ic_launcher.png")
im.resize((192,192), Image.LANCZOS).save(r"C:\Users\CZ2026\WorkBuddy\2026-11-25-15-47-30\ledger-apk\app\res\mipmap-xxxhdpi\ic_launcher.png")
