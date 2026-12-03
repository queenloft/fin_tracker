import struct
import zlib
import math
import os

def generate_expensify_icon(size):
    # Generates a premium dark OLED rounded squircle icon with an electric teal/cyan glowing 'E' & financial upward arrow
    width = size
    height = size
    raw_rows = []

    # Colors
    # Deep OLED glass gradient: from (15, 23, 42) to (8, 12, 20)
    # Accent gradient: Electric Cyan (6, 182, 212) -> Electric Emerald (16, 185, 129)
    # Inner shape: circular squircle with corner radius = size * 0.22
    corner_radius = size * 0.22

    cx = width / 2.0
    cy = height / 2.0

    for y in range(height):
        row = bytearray(b'\x00') # PNG filter type 0 (None)
        ny = y / float(height - 1)
        for x in range(width):
            nx = x / float(width - 1)
            
            # Squircle mask (superellipse n=4 or rounded rect)
            dx = abs(x - cx) - (cx - corner_radius)
            dy = abs(y - cy) - (cy - corner_radius)
            
            inside = False
            alpha = 255
            if dx <= 0 or dy <= 0:
                dist = 0.0
                inside = True
            else:
                dist = math.sqrt(dx*dx + dy*dy)
                if dist <= corner_radius:
                    inside = True
                    # anti-aliasing on outer edge
                    if corner_radius - dist < 1.0:
                        alpha = int(255 * max(0.0, corner_radius - dist))
                else:
                    inside = False
                    alpha = 0

            if not inside or alpha == 0:
                row.extend([0, 0, 0, 0])
                continue

            # Base gradient: #0F172A (top) to #050811 (bottom)
            base_r = int(15 * (1.0 - ny) + 5 * ny)
            base_g = int(23 * (1.0 - ny) + 8 * ny)
            base_b = int(42 * (1.0 - ny) + 17 * ny)

            # Draw outer frosted border
            is_border = False
            if dx > -2.0 and dy > -2.0 and dist > (corner_radius - 2.5):
                is_border = True
            elif (x < 3 or x >= width - 3 or y < 3 or y >= height - 3) and (dx <= 0 or dy <= 0):
                is_border = True

            if is_border:
                # 0x44FFFFFF frosted highlight
                base_r = min(255, base_r + 50)
                base_g = min(255, base_g + 70)
                base_b = min(255, base_b + 90)

            # Central Symbol: Modern Stylized "E" with Upward Arrow
            # Scale coordinates into normalized -1 to +1 box
            sx = (x - cx) / (size * 0.35)
            sy = (y - cy) / (size * 0.35)

            is_symbol = False
            # Back spine of E: sx in [-0.65, -0.3], sy in [-0.7, 0.7]
            if -0.65 <= sx <= -0.30 and -0.70 <= sy <= 0.70:
                is_symbol = True
            # Top bar of E: sx in [-0.3, 0.55], sy in [-0.70, -0.42]
            elif -0.30 < sx <= 0.55 and -0.70 <= sy <= -0.42:
                is_symbol = True
            # Mid bar of E: sx in [-0.3, 0.30], sy in [-0.14, 0.14]
            elif -0.30 < sx <= 0.30 and -0.14 <= sy <= 0.14:
                is_symbol = True
            # Bottom bar of E: sx in [-0.3, 0.55], sy in [0.42, 0.70]
            elif -0.30 < sx <= 0.55 and 0.42 <= sy <= 0.70:
                is_symbol = True
            # Dynamic upward financial arrow accent at top right
            # Arrow diagonal line: from (0.2, 0.2) towards (0.7, -0.7)
            # Arrow head: at (0.7, -0.7)
            elif (0.35 <= sx <= 0.70 and -0.70 <= sy <= -0.35):
                # Arrow triangle pointing top-right
                if (sx - 0.35) + (-sy - 0.35) >= 0.20:
                    is_symbol = True

            if is_symbol:
                # Vibrant gradient: Cyan (#06B6D4) -> Emerald (#10B981)
                t_sym = (sx + sy + 1.4) / 2.8
                t_sym = max(0.0, min(1.0, t_sym))
                sym_r = int(6 * (1.0 - t_sym) + 16 * t_sym)
                sym_g = int(182 * (1.0 - t_sym) + 185 * t_sym)
                sym_b = int(212 * (1.0 - t_sym) + 129 * t_sym)
                row.extend([sym_r, sym_g, sym_b, alpha])
            else:
                # Background glow around symbol
                center_dist = math.sqrt(sx*sx + sy*sy)
                if center_dist < 1.1:
                    glow = (1.1 - center_dist) * 0.35
                    glow_r = int(base_r + (6 - base_r) * glow)
                    glow_g = int(base_g + (182 - base_g) * glow)
                    glow_b = int(base_b + (212 - base_b) * glow)
                    row.extend([glow_r, glow_g, glow_b, alpha])
                else:
                    row.extend([base_r, base_g, base_b, alpha])

        raw_rows.append(bytes(row))

    # Construct PNG binary
    png_data = bytearray(b'\x89PNG\r\n\x1a\n')
    
    # IHDR Chunk
    ihdr = struct.pack('>IIBBBBB', width, height, 8, 6, 0, 0, 0)
    ihdr_crc = zlib.crc32(b'IHDR' + ihdr)
    png_data.extend(struct.pack('>I', len(ihdr)) + b'IHDR' + ihdr + struct.pack('>I', ihdr_crc))

    # IDAT Chunk
    raw_data = b''.join(raw_rows)
    compressed = zlib.compress(raw_data, 9)
    idat_crc = zlib.crc32(b'IDAT' + compressed)
    png_data.extend(struct.pack('>I', len(compressed)) + b'IDAT' + compressed + struct.pack('>I', idat_crc))

    # IEND Chunk
    iend_crc = zlib.crc32(b'IEND')
    png_data.extend(struct.pack('>I', 0) + b'IEND' + struct.pack('>I', iend_crc))

    return bytes(png_data)

# Density map for Android mipmaps
densities = {
    'mipmap-mdpi': 48,
    'mipmap-hdpi': 72,
    'mipmap-xhdpi': 96,
    'mipmap-xxhdpi': 144,
    'mipmap-xxxhdpi': 192,
}

base_res_dir = 'android/app/src/main/res'
for folder, size in densities.items():
    folder_path = os.path.join(base_res_dir, folder)
    os.makedirs(folder_path, exist_ok=True)
    file_path = os.path.join(folder_path, 'ic_launcher.png')
    png_bytes = generate_expensify_icon(size)
    with open(file_path, 'wb') as f:
        f.write(png_bytes)
    print(f"Generated {file_path} ({size}x{size})")

# Also save high-res 512x512 preview/store icon
store_icon = generate_expensify_icon(512)
with open('android/app/src/main/res/drawable/ic_launcher_web.png', 'wb') as f:
    f.write(store_icon)
print("Generated 512x512 store icon in drawable/ic_launcher_web.png")
