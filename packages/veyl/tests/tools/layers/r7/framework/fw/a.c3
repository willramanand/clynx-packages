module fw::a;
$include("src/ui/elements.c3");
char[*] A = $embed("../src/secret.bin");
char[*] B = $embed(PATH);
String C = $exec("C:/tools/gen.exe");
char[*] D = $embed("ROADMAP.md");
char[*] E = $embed("../../ROADMAP.md");
String F = $exec("framework/gen.c3", { "--out", "../../src/x" });
