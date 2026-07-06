import Phaser from "phaser";
import { fieldAssets } from "../data/field";
import { SceneKeys } from "../game/SceneKeys";

export class PreloadScene extends Phaser.Scene {
  constructor() {
    super(SceneKeys.Preload);
  }

  preload(): void {
    fieldAssets.forEach((asset) => {
      this.load.image(asset.id, asset.path);
    });
  }

  create(): void {
    this.scene.start(SceneKeys.Title);
  }
}
