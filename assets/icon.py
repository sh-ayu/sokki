# 線の途中のキャレット。アプリのアイコンを作る（要 Pillow）。
from pathlib import Path
from PIL import Image, ImageDraw
S = 1024
im = Image.new("RGBA", (S, S))
d = ImageDraw.Draw(im)
d.rounded_rectangle((32, 32, S - 32, S - 32), 220, fill="#0F3A33")
d.rectangle((200, 540, 560, 636), fill="#E3F1E8")
d.rectangle((640, 270, 736, 754), fill="#FF8A5B")
im.save(Path(__file__).with_name("sokki.ico"), sizes=[(n, n) for n in (16, 20, 24, 32, 48, 64, 128, 256)])
