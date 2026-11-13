module fw::a;
$include("src/ui/elements.c3");
char[*] A = $embed("../src/secret.bin");
char[*] B = $embed(PATH);
String C = $exec("C:/tools/gen.exe");
