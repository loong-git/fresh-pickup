from pathlib import Path
from PIL import Image

# Use the user-supplied logo without redrawing or changing its text.
root = Path(__file__).resolve().parent.parent
folder = root / 'static/images'
artwork = Image.open(root / 'branding/kuaintu-delivery-original.png').convert('RGBA')
artwork = artwork.resize((512, 512), Image.Resampling.LANCZOS)
artwork.save(folder / 'kuaintu-rider-logo.png', optimize=True)
avatar = Image.new('RGBA', artwork.size, 'white')
avatar.alpha_composite(artwork)
avatar.convert('RGB').save(folder / 'kuaintu-delivery-avatar.png', optimize=True)
