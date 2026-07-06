import Phaser from "phaser";
import { SceneKeys } from "../game/SceneKeys";

export class FieldScene extends Phaser.Scene {
  constructor() {
    super(SceneKeys.Field);
  }

  create(): void {
    const centerX = 320;
    const centerY = 180;

    this.add
      .text(centerX, centerY - 75, "CHAPTER 1", {
        fontFamily: "monospace",
        fontSize: "20px",
        color: "#ffffff",
      })
      .setOrigin(0.5);

    this.add
      .text(centerX, centerY - 35, "Field Scene", {
        fontFamily: "monospace",
        fontSize: "14px",
        color: "#ffcc66",
      })
      .setOrigin(0.5);

    this.add
      .text(centerX, centerY - 5, "Panel map will be implemented here.", {
        fontFamily: "monospace",
        fontSize: "10px",
        color: "#aaaaaa",
      })
      .setOrigin(0.5);

    this.add
      .text(centerX, centerY + 40, "Press B to battle test", {
        fontFamily: "monospace",
        fontSize: "10px",
        color: "#ffcc66",
      })
      .setOrigin(0.5);

    this.add
      .text(centerX, centerY + 65, "Press ESC to return title", {
        fontFamily: "monospace",
        fontSize: "10px",
        color: "#777777",
      })
      .setOrigin(0.5);

    this.input.keyboard?.once("keydown-ESC", () => {
      this.scene.start(SceneKeys.Title);
    });

    this.input.keyboard?.once("keydown-B", () => {
      this.scene.start(SceneKeys.Battle, {
        encounterId: "ENC_001",
      });
    });
  }
}
