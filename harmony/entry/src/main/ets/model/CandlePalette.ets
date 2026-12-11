function rgb(r: number, g: number, b: number): number[] {
  const color: number[] = [r, g, b];
  return color;
}

function hexByte(value: number): string {
  const digits: string[] = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'A', 'B', 'C', 'D', 'E', 'F'];
  let byte: number = Math.round(value * 255);
  if (byte < 0) {
    byte = 0;
  }
  if (byte > 255) {
    byte = 255;
  }
  const high: number = Math.floor(byte / 16);
  const low: number = byte % 16;
  return digits[high] + digits[low];
}

export function rgbToCss(rgbValue: number[], alpha: number = 1): string {
  const r: number = Math.round(rgbValue[0] * 255);
  const g: number = Math.round(rgbValue[1] * 255);
  const b: number = Math.round(rgbValue[2] * 255);
  const css: string = `rgba(${r},${g},${b},${alpha})`;
  return css;
}

export class CandlePalette {
  id: string;
  name: string;
  bodyShade: number[];
  bodyMid: number[];
  bodyLight: number[];
  bodyShadeRight: number[];
  poolTop: number[];
  poolMid: number[];
  poolBottom: number[];
  dripLight: number[];
  dripShade: number[];
  dripDrop: number[];

  constructor(
    id: string,
    name: string,
    bodyShade: number[],
    bodyMid: number[],
    bodyLight: number[],
    bodyShadeRight: number[],
    poolTop: number[],
    poolMid: number[],
    poolBottom: number[],
    dripLight: number[],
    dripShade: number[],
    dripDrop: number[]
  ) {
    this.id = id;
    this.name = name;
    this.bodyShade = bodyShade;
    this.bodyMid = bodyMid;
    this.bodyLight = bodyLight;
    this.bodyShadeRight = bodyShadeRight;
    this.poolTop = poolTop;
    this.poolMid = poolMid;
    this.poolBottom = poolBottom;
    this.dripLight = dripLight;
    this.dripShade = dripShade;
    this.dripDrop = dripDrop;
  }

  static all(): CandlePalette[] {
    const honey: CandlePalette = new CandlePalette(
      'honey', '琥珀蜜',
      rgb(0.72, 0.50, 0.22),
      rgb(0.96, 0.76, 0.40),
      rgb(1.00, 0.89, 0.62),
      rgb(0.77, 0.55, 0.26),
      rgb(1.00, 0.86, 0.55),
      rgb(0.96, 0.72, 0.36),
      rgb(0.82, 0.56, 0.26),
      rgb(1.00, 0.88, 0.60),
      rgb(0.83, 0.60, 0.28),
      rgb(1.00, 0.93, 0.72)
    );
    const crimson: CandlePalette = new CandlePalette(
      'crimson', '胭脂红',
      rgb(0.60, 0.17, 0.16),
      rgb(0.84, 0.29, 0.25),
      rgb(0.96, 0.52, 0.44),
      rgb(0.66, 0.21, 0.19),
      rgb(0.99, 0.60, 0.50),
      rgb(0.93, 0.42, 0.34),
      rgb(0.78, 0.27, 0.23),
      rgb(0.97, 0.55, 0.46),
      rgb(0.75, 0.25, 0.22),
      rgb(1.00, 0.68, 0.58)
    );
    const plum: CandlePalette = new CandlePalette(
      'plum', '桑葚紫',
      rgb(0.42, 0.24, 0.45),
      rgb(0.68, 0.44, 0.70),
      rgb(0.88, 0.68, 0.88),
      rgb(0.47, 0.28, 0.50),
      rgb(0.92, 0.74, 0.92),
      rgb(0.76, 0.52, 0.78),
      rgb(0.56, 0.34, 0.58),
      rgb(0.90, 0.70, 0.90),
      rgb(0.58, 0.36, 0.60),
      rgb(0.96, 0.80, 0.96)
    );
    const champagne: CandlePalette = new CandlePalette(
      'champagne', '香槟米白',
      rgb(0.78, 0.72, 0.60),
      rgb(0.99, 0.96, 0.88),
      rgb(1.00, 0.98, 0.93),
      rgb(0.82, 0.75, 0.62),
      rgb(1.00, 0.94, 0.83),
      rgb(0.93, 0.84, 0.68),
      rgb(0.80, 0.70, 0.55),
      rgb(1.00, 0.97, 0.89),
      rgb(0.88, 0.81, 0.67),
      rgb(0.97, 0.93, 0.83)
    );
    const palettes: CandlePalette[] = [honey, crimson, plum, champagne];
    return palettes;
  }

  static palette(id?: string): CandlePalette {
    const palettes: CandlePalette[] = CandlePalette.all();
    for (let i: number = 0; i < palettes.length; i++) {
      const item: CandlePalette = palettes[i];
      if (item.id === id) {
        return item;
      }
    }
    for (let i: number = 0; i < palettes.length; i++) {
      const item: CandlePalette = palettes[i];
      if (item.id === 'crimson') {
        return item;
      }
    }
    throw new Error('默认配色缺失');
  }

  swatch(): string {
    const hex: string = '#' + hexByte(this.bodyMid[0]) + hexByte(this.bodyMid[1]) + hexByte(this.bodyMid[2]);
    return hex;
  }

  toRgbArray(): number[] {
    const result: number[] = this.bodyMid.slice();
    return result;
  }
}
