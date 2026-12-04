{ lib, writeTextFile, python3 }:

writeTextFile {
  name = "willosctl";
  destination = "/bin/willosctl";
  executable = true;
  text = "#!${python3.interpreter}\n" + builtins.readFile ./willosctl.py;
  meta = {
    description = "Backend JSON do WillOS Center";
    mainProgram = "willosctl";
    platforms = lib.platforms.linux;
  };
}
