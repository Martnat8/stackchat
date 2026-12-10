import { writeFileSync } from 'node:fs';

// Match the atlas layout in ChatStack.lua. The final tile holds the leading edge highlight.
const size = 512;
const tileSize = 32;
const maxRadius = 24;
const steps = 8;
const samples = 8;
const glintSize = 24;
const headerSize = 18;
const image = Buffer.alloc(headerSize + size * size * 4, 255);
image.fill(0, 0, headerSize);
image[2] = 2; // Uncompressed true-color TGA with a bottom-left origin.
image.writeUInt16LE(size, 12);
image.writeUInt16LE(size, 14);
image[16] = 32;
image[17] = 8;
for (let alpha = headerSize + 3; alpha < image.length; alpha += 4) image[alpha] = 0;

function writeAlpha(tile, x, y, alpha) {
  const columns = size / tileSize;
  const left = (tile % columns) * tileSize + 1;
  const top = Math.floor(tile / columns) * tileSize + 1;
  const pixel = (size - 1 - top - y) * size + left + x;
  image[headerSize + pixel * 4 + 3] = Math.round(255 * alpha);
}

for (let radius = 1; radius <= maxRadius; radius++) {
  const inner = Math.max(0, radius - 2);
  for (let y = 0; y < radius; y++) {
    for (let x = 0; x < radius; x++) {
      const coverage = Array(steps + 1).fill(0);
      for (let dy = 0; dy < samples; dy++) {
        for (let dx = 0; dx < samples; dx++) {
          const left = radius - x - (dx + 0.5) / samples;
          const up = radius - y - (dy + 0.5) / samples;
          const distance = left * left + up * up;
          if (distance > radius * radius) continue;
          coverage[0]++;
          if (distance < inner * inner) continue;
          const firstStep = Math.ceil(steps * Math.atan2(up, left) / (Math.PI / 2));
          for (let step = firstStep; step <= steps; step++) coverage[step]++;
        }
      }
      for (let step = 0; step <= steps; step++) {
        const tile = (radius - 1) * (steps + 1) + step;
        writeAlpha(tile, x, y, coverage[step] / (samples * samples));
      }
    }
  }
}

const glintTile = (size / tileSize) ** 2 - 1;
const glintRadius = glintSize / 2;
for (let y = 0; y < glintSize; y++) {
  for (let x = 0; x < glintSize; x++) {
    const distance = Math.hypot(x + 0.5 - glintRadius, y + 0.5 - glintRadius) / glintRadius;
    const halo = 0.65 * Math.max(0, 1 - distance) ** 2;
    const core = 0.55 * Math.max(0, 1 - 3 * distance);
    writeAlpha(glintTile, x, y, Math.min(1, halo + core));
  }
}

writeFileSync(new URL('../StackChat/ChatCorners.tga', import.meta.url), image);
