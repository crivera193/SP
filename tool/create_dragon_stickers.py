"""Rebuild the Shattered Dragon badge set."""
from create_landmark_stickers import SOURCES, STYLES, build

if __name__ == "__main__":
    for style in STYLES:
        build("dragon", *SOURCES["dragon"], style)
