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

export class BattlePixelText extends Phaser.GameObjects.Container {
  private glyphs: Phaser.GameObjects.Image[] = [];
  private textValue = "";
  private align: BattlePixelTextAlign = "left";
  private tintColor = BATTLE_PIXEL_FONT_DEFAULT_TINT;
  private letterSpacing = BATTLE_PIXEL_FONT_LETTER_SPACING;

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

  setScale(x = 1, y?: number): this {
    const scale = Math.max(1, Math.trunc(x));
    super.setScale(scale, Math.max(1, Math.trunc(y ?? scale)));

    return this;
  }

  private layoutGlyphs(): void {
    const textLength = this.textValue.length;
    const width = this.getTextWidth(textLength);
    const offsetX = this.getAlignOffsetX(width);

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
