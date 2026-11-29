import 'dart:convert';

import 'api_models.dart';
import 'platform.dart';

// Cópias locais das respostas, para o app abrir sem rede: catálogo da Home
// (GET /home) e carrinho. O servidor continua sendo a fonte oficial: a cópia
// só aparece até a resposta dele chegar, ou sem rede.
class LocalCache {
  const LocalCache([this._store = const LocalStore()]);

  static const _homeKey = 'cache_home';
  static const _cartKey = 'cache_cart';
  final LocalStore _store;

  Future<HomeDto?> home() => _read(_homeKey, HomeDto.fromJson);

  Future<CartDto?> cart() => _read(_cartKey, CartDto.fromJson);

  Future<void> saveHome(Json json) => _store.write(_homeKey, jsonEncode(json));

  // null apaga a cópia (pedido criado: o servidor esvaziou o carrinho).
  Future<void> saveCart(Json? json) =>
      _store.write(_cartKey, json == null ? null : jsonEncode(json));

  // Ao sair da conta ou entrar em outra: não mostrar os dados de antes.
  Future<void> clear() async {
    await _store.write(_homeKey, null);
    await _store.write(_cartKey, null);
  }

  // Cópia corrompida ou de uma versão antiga do app vale como "sem cópia".
  Future<T?> _read<T>(String key, T Function(Json) parse) async {
    final text = await _store.read(key);
    if (text == null) return null;
    try {
      return parse(jsonDecode(text) as Json);
    } on Object {
      return null;
    }
  }
}
