import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rango/app.dart';
import 'package:rango/data/remote/local_cache.dart';
import 'package:rango/ui/cart/cart_screen.dart';
import 'package:rango/ui/components/offline_banner.dart';
import 'package:rango/ui/settings/settings_screen.dart';
import 'package:rango/ui/theme/rango_theme.dart';

import 'fake_backend.dart';

void main() {
  const banner = 'Você está offline';
  const networkError =
      'Não foi possível conectar ao servidor. Tente novamente.';
  const retry = Duration(seconds: 10);

  void setSize(WidgetTester tester, Size size) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
  }

  group('Cópias locais', () {
    test('Home e carrinho viram cópia; pedido e sair apagam', () async {
      setSavedSession('refresh-1');
      final backend = FakeBackend()..seedCart('p1', quantity: 2);
      final api = backend.api();
      expect(await api.restoreSession(), isTrue);
      expect(await api.cachedHome(), isNull);
      expect(await api.cachedCart(), isNull);

      await api.home();
      expect((await api.cachedHome())!.userName, 'Marina Alves');
      await api.cart();
      expect((await api.cachedCart())!.itemCount, 2);
      await api.addToCart('p2');
      expect((await api.cachedCart())!.itemCount, 3);

      // O servidor esvazia o carrinho ao criar o pedido.
      await api.placeOrder(addressId: 1, paymentMethodId: 1);
      expect(await api.cachedCart(), isNull);
      expect(await api.cachedHome(), isNotNull);

      await api.logout();
      expect(await api.cachedHome(), isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), isEmpty);
    });

    test('entrar em outra conta apaga as cópias anteriores', () async {
      setSavedSession(null);
      final api = FakeBackend().api();
      await api.login('marina.alves@email.com', 'rango123', false);
      await api.home();
      expect(await api.cachedHome(), isNotNull);

      await api.login('marina.alves@email.com', 'rango123', false);
      expect(await api.cachedHome(), isNull);
    });

    test('cópia corrompida vale como sem cópia', () async {
      SharedPreferences.setMockInitialValues({
        'cache_home': '{quebrado',
        'cache_cart': '{"items": 1}',
      });
      const cache = LocalCache();
      expect(await cache.home(), isNull);
      expect(await cache.cart(), isNull);
    });
  });

  group('Offline com o app', () {
    Future<void> openApp(WidgetTester tester, FakeBackend backend) async {
      // Fecha o app anterior: a próxima abertura começa do zero, só com o que
      // ficou salvo no aparelho.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(RangoApp(api: backend.api()));
      await settle(tester);
    }

    // Abre com rede, passa pelo carrinho (que vira cópia) e volta à Home.
    Future<FakeBackend> openOnline(WidgetTester tester) async {
      setSize(tester, const Size(390, 844));
      setSavedSession('refresh-1');
      final backend = FakeBackend()..seedCart('p1', quantity: 2);
      await openApp(tester, backend);
      await tester.tap(find.byTooltip('Carrinho, 2 itens'));
      await settle(tester);
      await tester.binding.handlePopRoute();
      await settle(tester);
      return backend;
    }

    void setVisible(WidgetTester tester, bool visible) {
      final states = [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ];
      for (final state in visible ? states.reversed.skip(1) : states) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      if (visible) {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
      }
    }

    testWidgets('sem rede, abre com a Home e o carrinho salvos', (
      tester,
    ) async {
      final backend = await openOnline(tester);
      expect(find.text(banner), findsNothing);

      backend.offline = true;
      await openApp(tester, backend);
      expect(find.text(banner), findsOneWidget);
      expect(
        find.text('Exibindo dados salvos no dispositivo.'),
        findsOneWidget,
      );
      expect(find.text('Burger duplo cheddar'), findsWidgets);
      expect(find.textContaining('Marina'), findsWidgets);
      expect(find.text(networkError), findsNothing);

      // O carrinho salvo aparece, mas o pedido precisa do servidor.
      await tester.tap(find.byTooltip('Carrinho, 2 itens'));
      await settle(tester);
      expect(find.byType(CartScreen), findsOneWidget);
      expect(find.text('Burger duplo cheddar'), findsOneWidget);
      await tester.tap(find.text('Finalizar pedido'));
      await settle(tester);
      expect(
        find.text('Você está offline. Conecte-se para finalizar o pedido.'),
        findsOneWidget,
      );
      expect(find.byType(CartScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);

      // As abas não buscam nada offline, então não aparece aviso de erro.
      await tester.tap(find.text('Favoritos'));
      await settle(tester);
      await tester.tap(find.text('Pedidos'));
      await settle(tester);
      await tester.tap(find.text('Perfil'));
      await settle(tester);
      expect(find.text(networkError), findsNothing);
      expect(find.text('(11) 98876-4410'), findsNothing);

      // Com rede de novo, a próxima tentativa tira a faixa.
      backend.offline = false;
      backend.requests.clear();
      await tester.pump(retry);
      await settle(tester);
      expect(find.text(banner), findsNothing);
      expect(
        backend.requests,
        containsAll([
          'POST /auth/refresh',
          'GET /home',
          'GET /cart',
          'GET /me',
        ]),
      );
      // A aba aberta offline é recarregada.
      expect(find.text('(11) 98876-4410'), findsOneWidget);
    });

    testWidgets('sem rede e sem cópia mostra o erro, sem a faixa', (
      tester,
    ) async {
      setSize(tester, const Size(390, 844));
      setSavedSession('refresh-1');
      final backend = FakeBackend()..offline = true;
      await openApp(tester, backend);
      expect(find.text(networkError), findsOneWidget);
      expect(find.text(banner), findsNothing);
    });

    testWidgets('sincronizar sem rede mantém a tela e avisa', (tester) async {
      final backend = await openOnline(tester);
      await tester.tap(find.text('Perfil'));
      await settle(tester);
      await tester.tap(find.text('Configurações'));
      await settle(tester);
      expect(find.text('catálogo, carrinho e sessão salvos'), findsOneWidget);

      backend.offline = true;
      await tester.tap(find.text('Sincronizar agora'));
      await settle(tester);
      expect(
        find.text('Sem conexão. Exibindo dados salvos no aparelho.'),
        findsOneWidget,
      );
      expect(find.text('Dados sincronizados.'), findsNothing);
      expect(find.text(banner), findsOneWidget);
      expect(find.byType(SettingsScreen), findsOneWidget);

      backend.offline = false;
      await tester.pump(retry);
      await settle(tester);
      expect(find.text(banner), findsNothing);
    });

    testWidgets('em segundo plano não tenta reconectar', (tester) async {
      final backend = await openOnline(tester);
      backend.offline = true;
      await openApp(tester, backend);
      expect(find.text(banner), findsOneWidget);

      setVisible(tester, false);
      backend.offline = false;
      backend.requests.clear();
      await tester.pump(retry * 3);
      expect(backend.requests, isEmpty);

      // Ao voltar, tenta na hora.
      setVisible(tester, true);
      await settle(tester);
      expect(backend.requests, contains('GET /home'));
      expect(find.text(banner), findsNothing);
    });

    testWidgets('faixa cabe em tela estreita e no tema escuro', (tester) async {
      setSize(tester, const Size(320, 640));
      for (final theme in [RangoTheme.light, RangoTheme.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: const MediaQuery(
              data: MediaQueryData(padding: EdgeInsets.only(top: 24)),
              child: Align(
                alignment: Alignment.topCenter,
                child: OfflineBanner(),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text(banner), findsOneWidget);
        expect(tester.getTopLeft(find.byIcon(Icons.cloud_off_rounded)).dy, 33);
      }
    });
  });
}
