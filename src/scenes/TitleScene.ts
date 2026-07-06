import Phaser from "phaser";
import { SceneKeys } from "../game/SceneKeys";
import { resetVerticalSliceRuntime } from "../game/VerticalSliceRuntime";

export class TitleScene extends Phaser.Scene {
  constructor() {
    super(SceneKeys.Title);
  }

  create(): void {
    const centerX = 320;
    const centerY = 180;

    this.add
      .text(centerX, centerY - 55, "PROJECT-GM", {
        fontFamily: "monospace",
        fontSize: "24px",
        color: "#ffffff",
      })
      .setOrigin(0.5);

    this.add
      .text(centerX, centerY - 5, "Phaser 3 + TypeScript", {
        fontFamily: "monospace",
        fontSize: "12px",
        color: "#ffcc66",
      })
      .setOrigin(0.5);

    this.add
      .text(centerX, centerY + 25, "Press Enter", {
        fontFamily: "monospace",
        fontSize: "10px",
        color: "#aaaaaa",
      })
      .setOrigin(0.5);

    this.input.keyboard?.once("keydown-ENTER", () => {
      resetVerticalSliceRuntime();
      this.scene.start(SceneKeys.Field, {
        startMode: "new_game",
      });
    });
  }
}
