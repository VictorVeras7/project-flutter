import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import 'package:rango/app.dart';
import 'package:rango/data/avatar_image.dart';
import 'package:rango/data/checkout.dart';
import 'package:rango/data/profile.dart';
import 'package:rango/platform/camera.dart';
import 'package:rango/platform/local_notifications.dart';
import 'package:rango/ui/checkout/address_screen.dart';
import 'package:rango/ui/profile/edit_profile_screen.dart';
import 'package:rango/ui/profile/profile_screen.dart';
import 'package:rango/ui/settings/settings_screen.dart';
import 'package:rango/ui/theme/rango_theme.dart';

import 'fake_backend.dart';

// Câmera falsa: devolve a foto combinada, cancela (null) ou nega a permissão.
class FakeCamera implements AvatarCamera {
  Uint8List? photo;
  Object? error;
  var calls = 0;

  @override
  Future<Uint8List?> takePhoto({VoidCallback? onCaptured}) async {
    calls++;
    if (error case final e?) throw e;
    if (photo != null) onCaptured?.call();
    return photo;
  }
}

class FakeNotifications implements LocalNotifications {
  var permissionRequests = 0;
  final shown = <(int, String, String)>[];

  @override
  Future<void> requestPermission() async => permissionRequests++;

  @override
  Future<void> show(int id, String title, String body) async =>
      shown.add((id, title, body));
}

Uint8List jpeg({int width = 8, int height = 8}) =>
    img.encodeJpg(img.Image(width: width, height: height));

void main() {
  Finder field(String hint) => find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.hintText == hint,
  );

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

  Future<void> pumpScreen(
    WidgetTester tester,
    Widget screen, {
    Size size = const Size(390, 844),
    ThemeData? theme,
  }) async {
    setSize(tester, size);
    await tester.pumpWidget(
      MaterialApp(theme: theme ?? RangoTheme.light, home: screen),
    );
  }

  const marina = Profile(
    name: 'Marina Alves',
    email: 'marina.alves@email.com',
    phone: '(11) 98876-4410',
  );

  group('Regras', () {
    test('mesmas regras do cadastro para o perfil', () {
      expect(
        validateProfile(
          name: 'Marina Alves',
          email: 'marina@email.com',
          phone: '(11) 98876-4410',
        ),
        isEmpty,
      );
      expect(validateProfile(name: 'Ma', email: 'x', phone: '1199'), {
        'name': 'Informe seu nome completo.',
        'email': 'E-mail inválido.',
        'phone': 'Telefone incompleto.',
      });
      expect(
        validateProfile(
          name: 'Marina',
          email: 'm@email.com',
          phone: '119887644101',
        ),
        {'phone': 'Telefone incompleto.'},
      );
    });

    test('foto vira quadrado de 512 px em JPEG', () {
      final square = squareAvatar(jpeg(width: 800, height: 600))!;
      final decoded = img.decodeJpg(square)!;
      expect((decoded.width, decoded.height), (avatarSize, avatarSize));
      expect(squareAvatar(Uint8List.fromList([1, 2, 3])), isNull);
    });

    test('rotação do EXIF é aplicada antes do recorte', () {
      // Metade esquerda vermelha e direita azul, gravada "deitada" (EXIF 6 =
      // girar 90° no sentido horário): em pé, o vermelho fica em cima.
      final photo = img.Image(width: 200, height: 100);
      for (final p in photo) {
        p
          ..r = p.x < 100 ? 255 : 0
          ..g = 0
          ..b = p.x < 100 ? 0 : 255;
      }
      photo.exif.imageIfd.orientation = 6;
      final square = img.decodeJpg(squareAvatar(img.encodeJpg(photo))!)!;

      bool red(img.Pixel p) => p.r > 150 && p.b < 100;
      expect(red(square.getPixel(400, 60)), isTrue);
      expect(red(square.getPixel(100, 450)), isFalse);
    });
  });

  group('Editar perfil', () {
    Widget editScreen({
      Profile profile = marina,
      SaveProfile? onSave,
      VoidCallback? onBack,
      VoidCallback? onTakePhoto,
      VoidCallback? onRemovePhoto,
      bool savingPhoto = false,
    }) => EditProfileScreen(
      profile: profile,
      savingPhoto: savingPhoto,
      onBack: onBack ?? () {},
      onSave:
          onSave ??
          ({required name, required email, required phone}) async => const {},
      onTakePhoto: onTakePhoto ?? () {},
      onRemovePhoto: onRemovePhoto ?? () {},
    );

    testWidgets('campos preenchidos e textos do protótipo', (tester) async {
      await pumpScreen(tester, editScreen());

      for (final text in [
        'Editar perfil',
        'Salvar',
        'MA',
        'Alterar foto',
        'Nome completo',
        'E-mail',
        'Telefone',
        'Marina Alves',
        'marina.alves@email.com',
        '(11) 98876-4410',
        'Salvar alterações',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.bySemanticsLabel('Alterar foto do perfil'), findsOneWidget);
    });

    testWidgets('não salva com erro e mostra o erro do servidor', (
      tester,
    ) async {
      final saved = <String>[];
      var closed = false;
      var reply = const {'email': 'Este e-mail já está cadastrado.'};
      await pumpScreen(
        tester,
        editScreen(
          onBack: () => closed = true,
          onSave: ({required name, required email, required phone}) async {
            saved.add('$name|$email|$phone');
            return reply;
          },
        ),
      );

      await tester.enterText(field('Seu nome'), 'Ma');
      await tester.tap(find.text('Salvar alterações'));
      await tester.pump();
      expect(find.text('Informe seu nome completo.'), findsOneWidget);
      expect(saved, isEmpty);

      await tester.enterText(field('Seu nome'), 'Marina Souza');
      await tester.pump();
      expect(find.text('Informe seu nome completo.'), findsNothing);
      await tester.enterText(field('voce@email.com'), 'usado@email.com');
      await tester.tap(find.text('Salvar'));
      await tester.pump();
      expect(saved, ['Marina Souza|usado@email.com|(11) 98876-4410']);
      expect(find.text('Este e-mail já está cadastrado.'), findsOneWidget);
      expect(closed, isFalse);

      reply = const {};
      await tester.tap(find.text('Salvar alterações'));
      await tester.pump();
      expect(closed, isTrue);
    });

    testWidgets('folha da foto: tirar, remover só com foto e cancelar', (
      tester,
    ) async {
      var took = 0;
      var removed = 0;
      await pumpScreen(
        tester,
        editScreen(onTakePhoto: () => took++, onRemovePhoto: () => removed++),
      );

      await tester.tap(find.bySemanticsLabel('Alterar foto do perfil'));
      await tester.pumpAndSettle();
      expect(find.text('Foto do perfil'), findsOneWidget);
      expect(find.text('Tirar foto'), findsOneWidget);
      expect(find.text('Remover foto'), findsNothing);
      // A galeria ficou de fora, como no KMP.
      expect(find.text('Escolher da galeria'), findsNothing);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Foto do perfil'), findsNothing);

      await tester.tap(find.text('Alterar foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tirar foto'));
      await tester.pumpAndSettle();
      expect(took, 1);
      expect(find.text('Foto do perfil'), findsNothing);

      await pumpScreen(
        tester,
        editScreen(
          profile: const Profile(
            name: 'Marina Alves',
            email: 'marina.alves@email.com',
            phone: '(11) 98876-4410',
            avatarUrl: 'http://api/uploads/avatars/1-a.jpg',
          ),
          onRemovePhoto: () => removed++,
        ),
      );
      await tester.tap(find.text('Alterar foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remover foto'));
      await tester.pumpAndSettle();
      expect(removed, 1);
    });

    testWidgets('enviando a foto mostra o carregamento no avatar', (
      tester,
    ) async {
      await pumpScreen(tester, editScreen(savingPhoto: true));
      expect(find.bySemanticsLabel('Enviando foto'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('cabe em tela estreita e no tema escuro', (tester) async {
      await pumpScreen(
        tester,
        editScreen(),
        size: const Size(320, 640),
        theme: RangoTheme.dark,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Editar endereço', () {
    const casa = Address(
      id: 1,
      label: 'Casa',
      street: 'Rua das Palmeiras, 128',
      line: 'Rua das Palmeiras, 128 · apto 42',
      cityLine: 'Pinheiros · São Paulo',
      selected: true,
      form: AddressForm(
        cep: '05422-030',
        street: 'Rua das Palmeiras, 128',
        complement: 'apto 42',
        neighborhood: 'Pinheiros',
        city: 'São Paulo',
      ),
    );

    testWidgets('lápis abre o formulário preenchido, salva e exclui', (
      tester,
    ) async {
      final updated = <(int, AddressForm)>[];
      final deleted = <int>[];
      await pumpScreen(
        tester,
        AddressScreen(
          addresses: const [casa],
          selectedId: 1,
          loading: false,
          onBack: () {},
          onChoose: (_) {},
          onSave: (_) async => const {},
          onUpdate: (id, form) async {
            updated.add((id, form));
            return const {};
          },
          onDelete: (id) async {
            deleted.add(id);
            return true;
          },
          onConfirm: () async => true,
        ),
      );

      await tester.tap(find.byTooltip('Editar Casa'));
      await tester.pumpAndSettle();
      expect(find.text('Editar endereço'), findsOneWidget);
      expect(find.text('05422-030'), findsOneWidget);
      expect(find.text('apto 42'), findsOneWidget);
      expect(find.text('Excluir endereço'), findsOneWidget);

      await tester.enterText(field('Complemento'), '');
      await tester.tap(find.text('Salvar endereço'));
      await tester.pumpAndSettle();
      final (id, form) = updated.single;
      expect(id, 1);
      expect(form.complement, '');
      expect(form.toJson()['complement'], isNull);
      expect(find.text('Editar endereço'), findsNothing);

      await tester.tap(find.byTooltip('Editar Casa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Excluir endereço'));
      await tester.pumpAndSettle();
      expect(deleted, [1]);
      expect(find.text('Editar endereço'), findsNothing);

      // "Cadastrar novo endereço" troca a edição por um formulário vazio.
      await tester.tap(find.byTooltip('Editar Casa'));
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
        find.text('Cadastrar novo endereço'),
        find.byType(ListView),
        const Offset(0, -200),
      );
      await tester.tap(find.text('Cadastrar novo endereço'));
      await tester.pumpAndSettle();
      expect(find.text('Novo endereço'), findsOneWidget);
      expect(find.text('Excluir endereço'), findsNothing);
      expect(find.text('05422-030'), findsNothing);
    });
  });

  group('Com o back-end', () {
    Future<(FakeBackend, FakeCamera, FakeNotifications)> pumpLoggedIn(
      WidgetTester tester, {
      FakeBackend? backend,
    }) async {
      setSize(tester, const Size(390, 844));
      setSavedSession('refresh-1');
      final server = backend ?? FakeBackend();
      final camera = FakeCamera();
      final notifications = FakeNotifications();
      await tester.pumpWidget(
        RangoApp(
          api: server.api(),
          camera: camera,
          notifications: notifications,
        ),
      );
      await settle(tester);
      return (server, camera, notifications);
    }

    Future<void> openEditProfile(WidgetTester tester) async {
      await tester.tap(find.text('Perfil'));
      await settle(tester);
      await tester.tap(find.byType(OutlinedButton));
      await settle(tester);
      expect(find.byType(EditProfileScreen), findsOneWidget);
    }

    testWidgets('salva o perfil e volta com o nome novo', (tester) async {
      final (backend, _, _) = await pumpLoggedIn(tester);
      await openEditProfile(tester);

      await tester.enterText(field('Seu nome'), 'Marina Souza');
      await tester.enterText(field('voce@email.com'), 'usado@email.com');
      await tester.tap(find.text('Salvar alterações'));
      await settle(tester);
      expect(find.text('Este e-mail já está cadastrado.'), findsOneWidget);
      expect(find.byType(EditProfileScreen), findsOneWidget);

      await tester.enterText(field('voce@email.com'), 'marina.souza@email.com');
      await tester.tap(find.text('Salvar alterações'));
      await settle(tester);
      expect(backend.profilePatches.last, {
        'name': 'Marina Souza',
        'email': 'marina.souza@email.com',
        'phone': '(11) 98876-4410',
      });
      expect(find.text('Perfil atualizado com sucesso.'), findsOneWidget);
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.text('Marina Souza'), findsOneWidget);
      expect(find.text('marina.souza@email.com'), findsOneWidget);

      // A saudação da Home acompanha o nome.
      await tester.tap(find.text('Início'));
      await settle(tester);
      expect(find.textContaining('Marina'), findsWidgets);
    });

    testWidgets('"Dados pessoais" abre o Editar perfil e volta', (
      tester,
    ) async {
      await pumpLoggedIn(tester);
      await tester.tap(find.text('Perfil'));
      await settle(tester);
      await tester.tap(find.text('Configurações'));
      await settle(tester);
      await tester.tap(find.text('Dados pessoais'));
      await settle(tester);
      expect(find.byType(EditProfileScreen), findsOneWidget);

      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.byType(SettingsScreen), findsOneWidget);
    });

    testWidgets('foto pela câmera é enviada e pode ser removida', (
      tester,
    ) async {
      final (backend, camera, _) = await pumpLoggedIn(tester);
      final photo = jpeg();
      camera.photo = photo;
      await openEditProfile(tester);

      await tester.tap(find.text('Alterar foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tirar foto'));
      await tester.pumpAndSettle();
      expect(camera.calls, 1);
      expect(backend.avatarUploads.single, photo);
      expect(find.text('Foto atualizada.'), findsOneWidget);

      // Com foto, a folha ganha "Remover foto".
      await tester.tap(find.text('Alterar foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remover foto'));
      await tester.pumpAndSettle();
      expect(backend.requests, contains('DELETE /me/avatar'));
      expect(backend.avatarPath, isNull);
      expect(find.text('Foto removida.'), findsOneWidget);
    });

    testWidgets('câmera cancelada não envia e negada avisa', (tester) async {
      final (backend, camera, _) = await pumpLoggedIn(tester);
      await openEditProfile(tester);

      await tester.tap(find.text('Alterar foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tirar foto'));
      await tester.pumpAndSettle();
      expect(camera.calls, 1);
      expect(backend.requests, isNot(contains('PUT /me/avatar')));

      camera.error = const CameraDeniedException();
      await tester.tap(find.text('Alterar foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tirar foto'));
      await tester.pumpAndSettle();
      expect(
        find.text('Permita o acesso à câmera para tirar a foto.'),
        findsOneWidget,
      );
    });

    testWidgets('edita e exclui endereço pelo Perfil', (tester) async {
      final (backend, _, _) = await pumpLoggedIn(tester);
      await tester.tap(find.text('Perfil'));
      await settle(tester);
      await tester.tap(find.text('Endereços'));
      await settle(tester);
      expect(find.byType(AddressScreen), findsOneWidget);

      await tester.tap(find.byTooltip('Editar Trabalho'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Rua e número'), 'Av. Faria Lima, 3500');
      await tester.tap(find.text('Salvar endereço'));
      await settle(tester);
      expect(find.text('Endereço atualizado.'), findsOneWidget);
      expect(find.text('Av. Faria Lima, 3500 · 9º andar'), findsOneWidget);
      expect(backend.addresses[1]['street'], 'Av. Faria Lima, 3500');

      // Excluir o de entrega: o servidor escolhe o outro.
      await tester.tap(find.byTooltip('Editar Casa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Excluir endereço'));
      await settle(tester);
      // O aviso anterior sai antes de o novo entrar.
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Endereço removido.'), findsOneWidget);
      expect(find.text('Casa'), findsNothing);
      expect(backend.selectedAddressId, 2);

      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('1 salvo'), findsOneWidget);
    });

    Future<void> openTracking(WidgetTester tester) async {
      await tester.tap(find.text('Pedidos'));
      await settle(tester);
      await tester.tap(find.text('Acompanhar'));
      await settle(tester);
    }

    testWidgets('etapa nova do pedido vira notificação do sistema', (
      tester,
    ) async {
      final backend = FakeBackend();
      final order = backend.seedLiveOrder(step: 1);
      final (_, _, notifications) = await pumpLoggedIn(
        tester,
        backend: backend,
      );
      await openTracking(tester);
      // A primeira leitura não avisa: é a etapa que já estava.
      expect(notifications.shown, isEmpty);

      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
      expect(notifications.shown, [
        (
          order.id,
          'Saiu para entrega',
          'O entregador está levando seu pedido · ${order.code}',
        ),
      ]);

      await tester.binding.handlePopRoute();
      await settle(tester);
    });

    testWidgets('com "Pedidos" desligado não notifica', (tester) async {
      final backend = FakeBackend()..notifications['orders'] = false;
      backend.seedLiveOrder(step: 1);
      final (_, _, notifications) = await pumpLoggedIn(
        tester,
        backend: backend,
      );
      await openTracking(tester);
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
      expect(notifications.shown, isEmpty);

      await tester.binding.handlePopRoute();
      await settle(tester);
    });

    testWidgets('em segundo plano pausa e, ao voltar, atualiza e avisa', (
      tester,
    ) async {
      final backend = FakeBackend();
      final order = backend.seedLiveOrder(step: 0);
      final (_, _, notifications) = await pumpLoggedIn(
        tester,
        backend: backend,
      );
      await openTracking(tester);
      backend.requests.clear();

      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump(const Duration(seconds: 20));
      expect(backend.requests, isEmpty);
      expect(notifications.shown, isEmpty);

      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await settle(tester);
      expect(backend.requests, ['GET /orders/${order.code}']);
      expect(notifications.shown.single.$2, 'Em preparação');

      // E o acompanhamento continua a cada 5 s.
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
      expect(backend.requests, hasLength(2));

      await tester.binding.handlePopRoute();
      await settle(tester);
    });

    testWidgets('permissão é pedida ao confirmar pedido e religar "Pedidos"', (
      tester,
    ) async {
      final backend = FakeBackend()..seedCart('p1', quantity: 2);
      final (_, _, notifications) = await pumpLoggedIn(
        tester,
        backend: backend,
      );
      await tester.tap(find.byTooltip('Carrinho, 2 itens'));
      await settle(tester);
      await tester.tap(find.text('Finalizar pedido'));
      await settle(tester);
      await tester.tap(find.text('Confirmar pedido'));
      await settle(tester);
      expect(notifications.permissionRequests, 1);

      await tester.tap(find.text('Voltar ao início'));
      await settle(tester);
      await tester.tap(find.text('Perfil'));
      await settle(tester);
      await tester.tap(find.text('Configurações'));
      await settle(tester);
      await tester.tap(find.text('Notificações'));
      await settle(tester);
      await tester.tap(find.text('Pedidos'));
      await settle(tester);
      expect(notifications.permissionRequests, 1);
      await tester.tap(find.text('Pedidos'));
      await settle(tester);
      expect(notifications.permissionRequests, 2);
    });
  });
}
