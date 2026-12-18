import 'package:atelier_roman/ia/modeles.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('les morceaux d\'un modèle découpé sont listés dans l\'ordre', () {
    expect(morceauxDe('/m/Qwen-00001-of-00003.gguf'),
        ['/m/Qwen-00001-of-00003.gguf', '/m/Qwen-00002-of-00003.gguf', '/m/Qwen-00003-of-00003.gguf']);
    expect(morceauxDe('/m/gemma.gguf'), ['/m/gemma.gguf']);
  });
}
