import Phaser from "phaser";

export class PreloadScene extends Phaser.Scene {
  constructor() {
    super("PreloadScene");
  }

  preload(): void {
    // Later: load images, audio, JSON data here.
  }

  create(): void {
    this.scene.start("TitleScene");
  }
}
