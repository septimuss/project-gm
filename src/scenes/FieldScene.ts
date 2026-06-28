import Phaser from "phaser";
import { SceneKeys } from "../game/SceneKeys";

export class FieldScene extends Phaser.Scene {
  constructor() {
    super(SceneKeys.Field);
  }

  create(): void {
    this.add
      .text(160, 80, "CHAPTER 1", {
        fontFamily: "monospace",
        fontSize: "20px",
        color: "#ffffff",
      })
      .setOrigin(0.5);

    this.add
      .text(160, 115, "Field Scene", {
        fontFamily: "monospace",
        fontSize: "14px",
        color: "#ffcc66",
      })
      .setOrigin(0.5);

    this.add
      .text(160, 145, "Panel map will be implemented here.", {
        fontFamily: "monospace",
        fontSize: "10px",
        color: "#aaaaaa",
      })
      .setOrigin(0.5);

    this.add
      .text(160, 185, "Press B to battle test", {
        fontFamily: "monospace",
        fontSize: "10px",
        color: "#ffcc66",
      })
      .setOrigin(0.5);

    this.add
      .text(160, 205, "Press ESC to return title", {
        fontFamily: "monospace",
        fontSize: "10px",
        color: "#777777",
      })
      .setOrigin(0.5);

    this.input.keyboard?.once("keydown-ESC", () => {
      this.scene.start(SceneKeys.Title);
    });

    this.input.keyboard?.once("keydown-B", () => {
      this.scene.start(SceneKeys.Battle);
    });
  }
}
