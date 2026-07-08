import Phaser from "phaser";
import { battleAssets } from "../data/battle";
import { fieldAssets } from "../data/field";
import { SceneKeys } from "../game/SceneKeys";
import {
  BATTLE_PIXEL_FONT_FRAME_HEIGHT,
  BATTLE_PIXEL_FONT_FRAME_WIDTH,
  BATTLE_PIXEL_FONT_KEY,
  SILVER_FONT_KEY,
} from "../game/ui/battlePixelFontConfig";

export class PreloadScene extends Phaser.Scene {
  constructor() {
    super(SceneKeys.Preload);
  }

  preload(): void {
    this.loadImageAssets(fieldAssets);
    this.loadImageAssets(battleAssets);
    this.load.spritesheet(
      BATTLE_PIXEL_FONT_KEY,
      "/assets/fonts/battle_font_6x13.png",
      {
        frameWidth: BATTLE_PIXEL_FONT_FRAME_WIDTH,
        frameHeight: BATTLE_PIXEL_FONT_FRAME_HEIGHT,
        margin: 0,
        spacing: 0,
      },
    );
    this.load.font(SILVER_FONT_KEY, "/assets/fonts/Silver.ttf", "truetype");
  }

  private loadImageAssets(assets: { id: string; path: string }[]): void {
    assets.forEach((asset) => {
      this.load.image(asset.id, asset.path);
    });
  }

  create(): void {
    this.scene.start(SceneKeys.Title);
  }
}
