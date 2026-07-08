import Phaser from "phaser";
import { battleAssets } from "../data/battle";
import { fieldAssets } from "../data/field";
import { SceneKeys } from "../game/SceneKeys";

export class PreloadScene extends Phaser.Scene {
  constructor() {
    super(SceneKeys.Preload);
  }

  preload(): void {
    this.loadImageAssets(fieldAssets);
    this.loadImageAssets(battleAssets);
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
