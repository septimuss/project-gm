export const SceneKeys = {
  Boot: "BootScene",
  Preload: "PreloadScene",
  Title: "TitleScene",
  Opening: "OpeningScene",
  SaveSelect: "SaveSelectScene",
  Options: "OptionsScene",
  Help: "HelpScene",
  Field: "FieldScene",
  Battle: "BattleScene",
  Menu: "MenuScene",
} as const;

export type SceneKey = (typeof SceneKeys)[keyof typeof SceneKeys];
