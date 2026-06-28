import Phaser from "phaser";
import { runBattleActionSmokeTest } from "./dev/battleActionSmokeTest";
import { gameConfig } from "./game/config";

if (import.meta.env.DEV) {
  runBattleActionSmokeTest();
}

new Phaser.Game(gameConfig);
