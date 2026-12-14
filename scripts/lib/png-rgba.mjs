import zlib from "node:zlib";

/**
 * Minimal 8-bit RGB/RGBA PNG decoder for screenshot luminance checks (no native deps).
 * @param {Buffer} buf
 */
export function decodePngRgba(buf) {
  if (buf.readUInt32BE(0) !== 0x89504e47) throw new Error("not_png");
  let offset = 8;
  let width = 0;
  let height = 0;
  let colorType = 0;
  const idat = [];
  while (offset + 8 <= buf.length) {
    const len = buf.readUInt32BE(offset);
    const type = buf.toString("ascii", offset + 4, offset + 8);
    const data = buf.subarray(offset + 8, offset + 8 + len);
    if (type === "IHDR") {
      width = data.readUInt32BE(0);
      height = data.readUInt32BE(4);
      colorType = data[9];
    } else if (type === "IDAT") {
      idat.push(data);
    } else if (type === "IEND") {
      break;
    }
    offset += 12 + len;
  }
  if (width <= 0 || height <= 0) throw new Error("bad_png_dims");
  const bpp = colorType === 6 ? 4 : colorType === 2 ? 3 : 0;
  if (bpp === 0) throw new Error(`unsupported_color_type_${colorType}`);
  const inflated = zlib.inflateSync(Buffer.concat(idat));
  const stride = width * bpp;
  const rgba = new Uint8ClampedArray(width * height * 4);
  let inOff = 0;
  let prior = new Uint8Array(stride);
  for (let y = 0; y < height; y += 1) {
    const filter = inflated[inOff];
    inOff += 1;
    const row = inflated.subarray(inOff, inOff + stride);
    inOff += stride;
    const cur = new Uint8Array(stride);
    for (let i = 0; i < stride; i += 1) {
      const x = row[i];
      const a = i >= bpp ? cur[i - bpp] : 0;
      const b = prior[i];
      const c = i >= bpp ? prior[i - bpp] : 0;
      let v = x;
      if (filter === 1) v = (x + a) & 0xff;
      else if (filter === 2) v = (x + b) & 0xff;
      else if (filter === 3) v = (x + Math.floor((a + b) / 2)) & 0xff;
      else if (filter === 4) v = (x + paeth(a, b, c)) & 0xff;
      else if (filter !== 0) throw new Error(`bad_filter_${filter}`);
      cur[i] = v;
    }
    prior = cur;
    for (let x = 0; x < width; x += 1) {
      const o = (y * width + x) * 4;
      if (bpp === 4) {
        rgba[o] = cur[x * 4];
        rgba[o + 1] = cur[x * 4 + 1];
        rgba[o + 2] = cur[x * 4 + 2];
        rgba[o + 3] = cur[x * 4 + 3];
      } else {
        rgba[o] = cur[x * 3];
        rgba[o + 1] = cur[x * 3 + 1];
        rgba[o + 2] = cur[x * 3 + 2];
        rgba[o + 3] = 255;
      }
    }
  }
  return { width, height, rgba };
}

function paeth(a, b, c) {
  const p = a + b - c;
  const pa = Math.abs(p - a);
  const pb = Math.abs(p - b);
  const pc = Math.abs(p - c);
  if (pa <= pb && pa <= pc) return a;
  if (pb <= pc) return b;
  return c;
}