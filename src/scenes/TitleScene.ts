import Phaser from "phaser";

export class TitleScene extends Phaser.Scene {
  constructor() {
    super("TitleScene");
  }

  create(): void {
    this.add
      .text(160, 80, "PROJECT-GM", {
        fontFamily: "monospace",
        fontSize: "24px",
        color: "#ffffff",
      })
      .setOrigin(0.5);

    this.add
      .text(160, 130, "Phaser 3 + TypeScript", {
        fontFamily: "monospace",
        fontSize: "12px",
        color: "#ffcc66",
      })
      .setOrigin(0.5);

    this.add
      .text(160, 155, "Press Enter", {
        fontFamily: "monospace",
        fontSize: "10px",
        color: "#aaaaaa",
      })
      .setOrigin(0.5);

    this.input.keyboard?.once("keydown-ENTER", () => {
      this.scene.start("FieldScene");
    });
  }
}
