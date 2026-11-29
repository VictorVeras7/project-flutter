import 'package:shared_preferences/shared_preferences.dart';

// Endereço do back-end local: localhost nas duas plataformas, como no KMP.
// No Android, o localhost do aparelho é redirecionado para a máquina com
// `adb reverse tcp:3333 tcp:3333`. Em 10.0.2.2 o Android 17 exige a permissão
// de rede local concedida em tempo de execução, e o login trava sem ela.
const apiBaseUrl = 'http://localhost:3333';

// Armazenamento chave-valor do aparelho: SharedPreferences no Android e
// NSUserDefaults no iOS, como o LocalStore do KMP. Guarda a sessão e as cópias
// locais do catálogo e do carrinho.
class LocalStore {
  const LocalStore();

  Future<String?> read(String key) async =>
      (await SharedPreferences.getInstance()).getString(key);

  // null apaga a chave.
  Future<void> write(String key, String? value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value == null) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, value);
    }
  }
}

// Guarda o refresh token entre aberturas do app, quando "Manter conectado"
// está marcado. A chave é a mesma de antes: quem já estava conectado continua.
class SessionStorage {
  const SessionStorage([this._store = const LocalStore()]);

  static const _refreshTokenKey = 'refresh_token';
  final LocalStore _store;

  Future<String?> readRefreshToken() => _store.read(_refreshTokenKey);

  // null apaga o token salvo.
  Future<void> saveRefreshToken(String? token) =>
      _store.write(_refreshTokenKey, token);
}
