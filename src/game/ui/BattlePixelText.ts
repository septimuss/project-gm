import Phaser from "phaser";
import {
  BATTLE_PIXEL_FONT_CHARS,
  BATTLE_PIXEL_FONT_DEFAULT_TINT,
  BATTLE_PIXEL_FONT_FRAME_HEIGHT,
  BATTLE_PIXEL_FONT_FRAME_WIDTH,
  BATTLE_PIXEL_FONT_KEY,
  BATTLE_PIXEL_FONT_LETTER_SPACING,
} from "./battlePixelFontConfig";

export type BattlePixelTextAlign = "left" | "center" | "right";

const OUTLINE_OFFSETS = [
  { x: -1, y: 0 },
  { x: 1, y: 0 },
  { x: 0, y: -1 },
  { x: 0, y: 1 },
] as const;

export class BattlePixelText extends Phaser.GameObjects.Container {
  private outlineGlyphs: Phaser.GameObjects.Image[][] = OUTLINE_OFFSETS.map(
    () => [],
  );
  private glyphs: Phaser.GameObjects.Image[] = [];
  private textValue = "";
  private align: BattlePixelTextAlign = "left";
  private tintColor = BATTLE_PIXEL_FONT_DEFAULT_TINT;
  private letterSpacing = BATTLE_PIXEL_FONT_LETTER_SPACING;
  private outlineEnabled = false;
  private outlineColor = 0x000000;
  private outlineThickness = 0;

  constructor(scene: Phaser.Scene, x: number, y: number, text = "") {
    super(scene, Math.round(x), Math.round(y));
    scene.add.existing(this);
    this.setScale(1);
    this.setText(text);
  }

  setText(text: string): this {
    this.textValue = text.toUpperCase();
    this.layoutGlyphs();

    return this;
  }

  setAlign(align: BattlePixelTextAlign): this {
    this.align = align;
    this.layoutGlyphs();

    return this;
  }

  setTint(color: number): this {
    this.tintColor = color;
    this.glyphs.forEach((glyph) => glyph.setTint(color));

    return this;
  }

  setLetterSpacing(value: number): this {
    this.letterSpacing = Math.round(value);
    this.layoutGlyphs();

    return this;
  }

  setOutline(color: number, thickness = 1): this {
    this.outlineColor = color;
    this.outlineThickness = Math.min(Math.max(Math.trunc(thickness), 0), 1);
    this.outlineEnabled = this.outlineThickness > 0;
    this.layoutGlyphs();

    return this;
  }

  clearOutline(): this {
    this.outlineEnabled = false;
    this.outlineThickness = 0;
    this.hideOutlineGlyphs(0);

    return this;
  }

  setScale(x = 1, y?: number): this {
    const scale = Math.max(1, Math.trunc(x));
    super.setScale(scale, Math.max(1, Math.trunc(y ?? scale)));

    return this;
  }

  private layoutGlyphs(): void {
    const textLength = this.textValue.length;
    const width = this.getTextWidth(textLength);
    const offsetX = this.getAlignOffsetX(width);

    this.layoutOutlineGlyphs(textLength, offsetX);

    for (let index = 0; index < textLength; index += 1) {
      const glyph = this.glyphs[index] ?? this.createGlyph();
      const frame = this.getFrameIndex(this.textValue[index]);

      glyph
        .setFrame(frame)
        .setPosition(
          Math.round(
            offsetX +
              index *
                (BATTLE_PIXEL_FONT_FRAME_WIDTH + this.letterSpacing),
          ),
          0,
        )
        .setVisible(true)
        .setTint(this.tintColor);
    }

    for (let index = textLength; index < this.glyphs.length; index += 1) {
      this.glyphs[index].setVisible(false);
    }

    this.setSize(width, BATTLE_PIXEL_FONT_FRAME_HEIGHT);
  }

  private layoutOutlineGlyphs(textLength: number, offsetX: number): void {
    if (!this.outlineEnabled) {
      this.hideOutlineGlyphs(0);
      return;
    }

    OUTLINE_OFFSETS.forEach((offset, offsetIndex) => {
      const glyphs = this.outlineGlyphs[offsetIndex];

      for (let index = 0; index < textLength; index += 1) {
        const glyph = glyphs[index] ?? this.createOutlineGlyph(offsetIndex);
        const frame = this.getFrameIndex(this.textValue[index]);

        glyph
          .setFrame(frame)
          .setPosition(
            Math.round(
              offsetX +
                index *
                  (BATTLE_PIXEL_FONT_FRAME_WIDTH + this.letterSpacing) +
                offset.x * this.outlineThickness,
            ),
            offset.y * this.outlineThickness,
          )
          .setVisible(true)
          .setTint(this.outlineColor);
      }

      for (let index = textLength; index < glyphs.length; index += 1) {
        glyphs[index].setVisible(false);
      }
    });
  }

  private hideOutlineGlyphs(startIndex: number): void {
    this.outlineGlyphs.forEach((glyphs) => {
      for (let index = startIndex; index < glyphs.length; index += 1) {
        glyphs[index].setVisible(false);
      }
    });
  }

  private createGlyph(): Phaser.GameObjects.Image {
    const glyph = new Phaser.GameObjects.Image(
      this.scene,
      0,
      0,
      BATTLE_PIXEL_FONT_KEY,
      0,
    );
    glyph.setOrigin(0, 0);
    this.add(glyph);
    this.glyphs.push(glyph);

    return glyph;
  }

  private createOutlineGlyph(offsetIndex: number): Phaser.GameObjects.Image {
    const glyph = new Phaser.GameObjects.Image(
      this.scene,
      0,
      0,
      BATTLE_PIXEL_FONT_KEY,
      0,
    );
    glyph.setOrigin(0, 0);
    this.addAt(glyph, 0);
    this.outlineGlyphs[offsetIndex].push(glyph);

    return glyph;
  }

  private getFrameIndex(char: string): number {
    const index = BATTLE_PIXEL_FONT_CHARS.indexOf(char);

    return index >= 0 ? index : BATTLE_PIXEL_FONT_CHARS.indexOf("?");
  }

  private getTextWidth(textLength: number): number {
    if (textLength === 0) {
      return 0;
    }

    return (
      textLength * BATTLE_PIXEL_FONT_FRAME_WIDTH +
      (textLength - 1) * this.letterSpacing
    );
  }

  private getAlignOffsetX(width: number): number {
    if (this.align === "center") {
      return -Math.floor(width / 2);
    }

    if (this.align === "right") {
      return -width;
    }

    return 0;
  }
}
