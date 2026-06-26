import Phaser from "phaser";
import { SceneKeys } from "../game/SceneKeys";

export class PreloadScene extends Phaser.Scene {
  constructor() {
    super(SceneKeys.Preload);
  }

  preload(): void {
    // Later: load images, audio, JSON data here.
  }

  create(): void {
    this.scene.start(SceneKeys.Title);
  }
}
