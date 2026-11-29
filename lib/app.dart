import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/product.dart';
import 'data/profile.dart';
import 'data/remote/rango_api.dart';
import 'data/search.dart';
import 'platform/camera.dart';
import 'platform/local_notifications.dart';
import 'rango_store.dart';
import 'ui/cart/cart_screen.dart';
import 'ui/checkout/address_screen.dart';
import 'ui/checkout/checkout_screen.dart';
import 'ui/checkout/payment_screen.dart';
import 'ui/components/bottom_nav_bar.dart';
import 'ui/components/offline_banner.dart';
import 'ui/order/order_detail_screen.dart';
import 'ui/order/order_placed_screen.dart';
import 'ui/order/orders_screen.dart';
import 'ui/order/tracking_screen.dart';
import 'ui/components/auth_components.dart';
import 'ui/favorites/favorites_screen.dart';
import 'ui/home/home_screen.dart';
import 'ui/login/login_screen.dart';
import 'ui/product/product_screen.dart';
import 'ui/profile/edit_profile_screen.dart';
import 'ui/profile/profile_screen.dart';
import 'ui/search/search_screen.dart';
import 'ui/settings/settings_screen.dart';
import 'ui/signup/signup_screen.dart';
import 'ui/theme/rango_theme.dart';
import 'ui/welcome/welcome_screen.dart';

enum Screen {
  splash,
  welcome,
  login,
  signup,
  home,
  product,
  cart,
  checkout,
  address,
  payment,
  orderPlaced,
  tracking,
  orders,
  orderDetail,
  search,
  favorites,
  profile,
  editProfile,
  settings,
  themeSettings,
  notificationSettings,
}

// Telas com a barra inferior, e a aba de cada uma.
const _tabScreens = {
  Screen.home: NavTab.home,
  Screen.search: NavTab.search,
  Screen.orders: NavTab.orders,
  Screen.favorites: NavTab.favorites,
  Screen.profile: NavTab.profile,
};

class RangoApp extends StatefulWidget {
  const RangoApp({super.key, this.api, this.camera, this.notifications});

  // Os testes passam uma API com cliente falso; o app usa o back-end local.
  final RangoApi? api;
  // Os testes passam câmera e notificações falsas; o app usa os plugins.
  final AvatarCamera? camera;
  final LocalNotifications? notifications;

  @override
  State<RangoApp> createState() => _RangoAppState();
}

// O store fica acima do MaterialApp para o tema escolhido valer no app todo.
class _RangoAppState extends State<RangoApp> {
  late final _store = RangoStore(
    widget.api ?? RangoApi(),
    camera: widget.camera ?? DeviceCamera(),
    notifications: widget.notifications ?? DeviceNotifications(),
  );
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Acompanhamento do pedido só com o app visível.
    _lifecycle = AppLifecycleListener(
      onShow: () => _store.setAppVisible(true),
      onHide: () => _store.setAppVisible(false),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: _store.themePreference,
      builder: (context, theme, _) => MaterialApp(
        title: 'Rango',
        debugShowCheckedModeBanner: false,
        theme: RangoTheme.light,
        darkTheme: RangoTheme.dark,
        themeMode: switch (theme) {
          ThemePreference.light => ThemeMode.light,
          ThemePreference.dark => ThemeMode.dark,
          ThemePreference.system => ThemeMode.system,
        },
        // Ícones da barra de status pelo tema do app, não pelo do aparelho:
        // sem isso, ficam escuros sobre o fundo escuro.
        builder: (context, child) => AnnotatedRegion(
          value: Theme.of(context).brightness == Brightness.dark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark,
          child: child!,
        ),
        home: _AppHome(store: _store),
      ),
    );
  }
}

class _AppHome extends StatefulWidget {
  const _AppHome({required this.store});

  final RangoStore store;

  @override
  State<_AppHome> createState() => _AppHomeState();
}

class _AppHomeState extends State<_AppHome> {
  RangoStore get _store => widget.store;
  // Pilha do protótipo: voltar retorna para a tela anterior.
  final _stack = [Screen.splash];
  // Cada abertura do detalhe recomeça quantidade, adicionais e observações.
  var _productVisit = 0;

  @override
  void initState() {
    super.initState();
    _store.addListener(_showMessage);
    _store.onSessionExpired(() => _reset([Screen.welcome, Screen.login]));
    _store.onReconnect = _reloadScreen;
    _start();
  }

  @override
  void dispose() {
    _store.removeListener(_showMessage);
    super.dispose();
  }

  // Abertura: com sessão salva vai direto para a Home, já no tema salvo;
  // senão, boas-vindas.
  Future<void> _start() async {
    final restored = await _store.restoreSession();
    if (!mounted) return;
    if (restored) {
      await _store.loadSettings();
      if (!mounted) return;
      _enterHome();
    } else {
      _reset([Screen.welcome]);
    }
  }

  // Login ou cadastro: o tema da conta vale a partir daqui.
  void _signedIn() {
    _store.loadSettings();
    _enterHome();
  }

  // "Sair da conta" e "Limpar dados locais" voltam às boas-vindas.
  Future<void> _signOut(Future<void> Function() action) async {
    await action();
    _reset([Screen.welcome]);
  }

  // Conexão de volta: as abas abertas offline não buscaram nada. A Home, o
  // carrinho e os badges o store já atualiza.
  void _reloadScreen() {
    switch (_stack.last) {
      case Screen.profile || Screen.editProfile:
        _store.loadProfile();
      case Screen.favorites:
        _store.loadFavorites();
      case Screen.orders:
        _store.loadOrders(_store.ordersGroup);
      case Screen.search:
        _store.openSearch();
      default:
    }
  }

  // Pelo Perfil ("Editar perfil", botão e linha) ou por "Dados pessoais".
  void _openEditProfile() {
    _open(Screen.editProfile);
    if (_store.profile == null) _store.loadProfile();
  }

  void _openPayments() {
    _open(Screen.payment);
    // Pelo Perfil, as formas de pagamento podem ainda não ter vindo.
    if (_store.paymentMethods.isEmpty) _store.loadProfile();
  }

  // Erros e confirmações da API aparecem no aviso da parte de baixo da tela.
  void _showMessage() {
    final message = _store.message;
    if (message == null || !mounted) return;
    _store.clearMessage();
    showRangoToast(
      context,
      message.text,
      kind: switch (message.kind) {
        MessageKind.success => RangoToastKind.success,
        MessageKind.error => RangoToastKind.error,
        MessageKind.info => RangoToastKind.info,
      },
    );
  }

  void _comingSoon(String feature) => showRangoToast(
    context,
    '$feature estará disponível em breve.',
    kind: RangoToastKind.info,
  );

  void _open(Screen screen) => setState(() => _stack.add(screen));

  void _back() {
    switch (_stack.last) {
      case Screen.product:
        _store.closeProduct();
      // Saiu do acompanhamento: para de buscar o pedido a cada 5 s.
      case Screen.tracking:
        _store.stopTracking();
      case Screen.orderDetail:
        _store.closeOrder();
      default:
    }
    setState(_stack.removeLast);
  }

  void _reset(List<Screen> stack) {
    if (!mounted) return;
    setState(() {
      _stack
        ..clear()
        ..addAll(stack);
    });
  }

  void _enterHome() {
    _reset([Screen.home]);
    _store
      ..loadHome()
      ..loadNavBadges();
  }

  // Barra inferior. As abas ficam sobre a Home: voltar retorna ao Início.
  void _selectTab(NavTab tab) {
    final current = _tabScreens[_stack.last];
    if (tab == current) return;
    switch (tab) {
      case NavTab.home:
        _reset([Screen.home]);
      case NavTab.search:
        _reset([Screen.home, Screen.search]);
        _store.openSearch();
      case NavTab.orders:
        _reset([Screen.home, Screen.orders]);
      case NavTab.favorites:
        // A tela recarrega a lista ao abrir.
        _reset([Screen.home, Screen.favorites]);
      case NavTab.profile:
        // A tela recarrega o perfil ao abrir.
        _reset([Screen.home, Screen.profile]);
    }
  }

  // "Ver tudo" de uma seção da Home: busca com os filtros da seção.
  void _seeAll(ProductTag tag) {
    _reset([Screen.home, Screen.search]);
    _store.openSearch(filters: SearchFilters.forSection(tag));
  }

  // Produto aberto pelos resultados: o termo entra nas buscas recentes.
  void _openSearchResult(String id) {
    _store.saveRecentSearch();
    _openProduct(id);
  }

  void _openTracking(String code) {
    _open(Screen.tracking);
    _store.startTracking(code);
  }

  Future<void> _openOrder(String code) async {
    _open(Screen.orderDetail);
    final opened = await _store.openOrder(code);
    if (!opened && mounted && _stack.last == Screen.orderDetail) _back();
  }

  // "Pedir novamente": com itens no carrinho, abre o carrinho.
  Future<void> _reorder(String code) async {
    final added = await _store.reorder(code);
    if (added && mounted) _open(Screen.cart);
  }

  // As telas das abas ganham a barra inferior; a tela não reserva o espaço
  // de baixo do sistema, que fica com a barra. Com o teclado aberto a barra
  // some, para não subir junto e tomar o espaço da busca.
  Widget _withNav(Widget screen) {
    final tab = _tabScreens[_stack.last];
    if (tab == null) return screen;
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Column(
      children: [
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeBottom: !typing,
            child: screen,
          ),
        ),
        if (!typing)
          BottomNavBar(
            current: tab,
            onSelect: _selectTab,
            badges: {
              NavTab.orders: _store.liveOrderCount,
              NavTab.favorites: _store.favoriteCount,
            },
          ),
      ],
    );
  }

  // Offline, a faixa entra no topo e a tela não reserva de novo o espaço da
  // barra de status. A estrutura é a mesma com e sem faixa, para a tela não
  // perder o estado (rolagem, campos) quando a conexão cai ou volta.
  Widget _withOfflineBanner(Widget screen) {
    final offline = _store.offline;
    return Column(
      children: [
        if (offline) const OfflineBanner(),
        Expanded(
          child: Builder(
            builder: (context) => MediaQuery.removePadding(
              context: context,
              removeTop: offline,
              child: screen,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openProduct(String id) async {
    _productVisit++;
    _open(Screen.product);
    final opened = await _store.openProduct(id);
    // Não deu para carregar: o aviso já apareceu, volta para onde estava.
    if (!opened && mounted && _stack.last == Screen.product) _back();
  }

  void _openCart() {
    _open(Screen.cart);
    _store.loadCart();
  }

  void _openCheckout() {
    // Sem rede o carrinho continua visível, mas o pedido precisa do servidor.
    if (_store.offline) {
      showRangoToast(
        context,
        'Você está offline. Conecte-se para finalizar o pedido.',
        kind: RangoToastKind.info,
      );
      return;
    }
    _open(Screen.checkout);
    _store.loadCheckout();
  }

  void _openAddress() {
    _open(Screen.address);
    _store.loadAddresses();
  }

  Future<void> _confirmOrder() async {
    final placed = await _store.placeOrder();
    // Pedido feito: a pilha recomeça na tela de sucesso, como no protótipo.
    if (placed && mounted) _reset([Screen.orderPlaced]);
  }

  // Voltar do sistema na tela de sucesso vai para a Home, não fecha o app.
  void _handleBack() {
    if (_stack.last == Screen.orderPlaced) {
      _enterHome();
    } else {
      _back();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _stack.length == 1 && _stack.last != Screen.orderPlaced,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: ListenableBuilder(
        listenable: _store,
        builder: (context, _) => _withNav(
          _withOfflineBanner(switch (_stack.last) {
            Screen.splash => const _Splash(),
            Screen.welcome => WelcomeScreen(
              onLogin: () => _open(Screen.login),
              onSignup: () => _open(Screen.signup),
            ),
            Screen.login => LoginScreen(
              onBack: _back,
              authenticate: _store.login,
              onLoginSuccess: _signedIn,
              onForgotPassword: () => _comingSoon('Recuperar senha'),
              onSignup: () => _open(Screen.signup),
            ),
            Screen.signup => SignupScreen(
              onBack: _back,
              register: _store.register,
              onSignupSuccess: () {
                _signedIn();
                showRangoToast(context, 'Conta criada com sucesso!');
              },
              onLogin: () => _open(Screen.login),
            ),
            Screen.home => HomeScreen(
              userName: _store.userName,
              address: _store.address,
              cartCount: _store.cartCount,
              hasUnread: _store.unreadNotifications > 0,
              loading: _store.homeLoading,
              categories: _store.categories,
              sections: _store.sections,
              categoryProducts: _store.categoryProducts,
              favoriteIds: _store.favoriteIds,
              onCategoryChange: _store.loadCategory,
              onToggleFavorite: _store.toggleFavorite,
              onAddToCart: _store.addToCart,
              onOpenProduct: _openProduct,
              onOpenCart: _openCart,
              onOpenNotifications: () => _comingSoon('Notificações'),
              onOpenSearch: () => _selectTab(NavTab.search),
              onOpenProfile: () => _selectTab(NavTab.profile),
              onOpenAddress: _openAddress,
              onSeeAll: _seeAll,
            ),
            Screen.search => SearchScreen(
              query: _store.searchQuery,
              filters: _store.searchFilters,
              idle: _store.searchIdle,
              results: _store.searchResults,
              total: _store.searchTotal,
              recent: _store.recentSearches,
              suggestions: _store.suggestions,
              categories: _store.categories,
              favoriteIds: _store.favoriteIds,
              onQueryChanged: _store.setSearchQuery,
              onSubmit: _store.submitSearch,
              onPickTerm: _store.searchFor,
              onClearRecent: _store.clearRecentSearches,
              onApplyFilters: (filters) =>
                  _store.applySearchFilters(filters, announce: true),
              onChangeFilters: _store.applySearchFilters,
              onOpenProduct: _openSearchResult,
              onToggleFavorite: _store.toggleFavorite,
              onAddToCart: _store.addToCart,
            ),
            Screen.profile => ProfileScreen(
              profile: _store.profile,
              unreadCount: _store.unreadNotifications,
              addressCount: _store.addresses.length,
              paymentCount: _store.paymentMethods.length,
              theme: _store.themePreference.value,
              onLoad: _store.loadProfile,
              onOpenNotifications: () => _comingSoon('Notificações'),
              onEditProfile: _openEditProfile,
              onAddresses: _openAddress,
              onPayments: _openPayments,
              onSettings: () => _open(Screen.settings),
              onTheme: () => _open(Screen.themeSettings),
              onHelp: () => showRangoToast(
                context,
                'Central de ajuda em breve.',
                kind: RangoToastKind.info,
              ),
              onLogout: () => _signOut(_store.logout),
            ),
            Screen.editProfile => switch (_store.profile) {
              final profile? => EditProfileScreen(
                profile: profile,
                savingPhoto: _store.savingAvatar,
                onBack: _back,
                onSave: _store.updateProfile,
                onTakePhoto: _store.takeAvatarPhoto,
                onRemovePhoto: _store.removeAvatar,
              ),
              null => const _Splash(),
            },
            Screen.settings => SettingsScreen(
              theme: _store.themePreference.value,
              onBack: _back,
              onTheme: () => _open(Screen.themeSettings),
              onNotifications: () => _open(Screen.notificationSettings),
              onLanguage: () => showRangoToast(
                context,
                'Por enquanto, o app está disponível apenas em português.',
                kind: RangoToastKind.info,
              ),
              onPersonalData: _openEditProfile,
              onAddresses: _openAddress,
              onPayments: _openPayments,
              onSync: _store.syncNow,
              onClearData: () => _signOut(_store.clearLocalData),
              onHelp: () => showRangoToast(
                context,
                'Central de ajuda em breve.',
                kind: RangoToastKind.info,
              ),
              onTerms: () => _comingSoon('Termos e privacidade'),
            ),
            Screen.themeSettings => ThemeScreen(
              theme: _store.themePreference.value,
              onBack: _back,
              onSelect: _store.setTheme,
            ),
            Screen.notificationSettings => NotificationSettingsScreen(
              prefs: _store.notificationPrefs,
              onBack: _back,
              onToggle: _store.setNotification,
            ),
            Screen.favorites => FavoritesScreen(
              favorites: _store.favorites,
              onLoad: _store.loadFavorites,
              onOpenProduct: _openProduct,
              onRemove: _store.toggleFavorite,
              onAddToCart: _store.addToCart,
              onExplore: () => _selectTab(NavTab.home),
            ),
            Screen.product => ProductScreen(
              key: ValueKey(_productVisit),
              preview: _store.productPreview,
              detail: _store.productDetail,
              favorite: _store.favoriteIds.contains(
                _store.productDetail?.product.id ?? _store.productPreview?.id,
              ),
              onBack: _back,
              onToggleFavorite: _store.toggleFavorite,
              onAdd: _store.addToCart,
            ),
            Screen.cart => CartScreen(
              cart: _store.cart,
              loading: _store.cartLoading,
              onBack: _back,
              onOpenProduct: _openProduct,
              onChangeQuantity: _store.changeQuantity,
              onRemove: _store.removeLine,
              onClear: _store.clearCart,
              onApplyCoupon: _store.applyCoupon,
              onCheckout: _openCheckout,
              onContinueShopping: () => _reset([Screen.home]),
            ),
            Screen.checkout => CheckoutScreen(
              cart: _store.cart,
              address: _store.selectedAddress,
              payment: _store.selectedPayment,
              loading: _store.checkoutLoading,
              placing: _store.placingOrder,
              onBack: _back,
              onChangeAddress: () => _open(Screen.address),
              onChangePayment: () => _open(Screen.payment),
              onConfirm: _confirmOrder,
            ),
            Screen.address => AddressScreen(
              addresses: _store.addresses,
              selectedId: _store.selectedAddressId,
              loading: _store.checkoutLoading,
              onBack: _back,
              onChoose: _store.chooseAddress,
              onSave: _store.createAddress,
              onUpdate: _store.updateAddress,
              onDelete: _store.deleteAddress,
              onConfirm: _store.confirmAddress,
            ),
            Screen.payment => PaymentScreen(
              methods: _store.paymentMethods,
              selectedId: _store.selectedPaymentId,
              loading: _store.checkoutLoading,
              onBack: _back,
              onChoose: _store.choosePayment,
            ),
            Screen.orderPlaced => switch (_store.lastOrder) {
              final order? => OrderPlacedScreen(
                order: order,
                onTrack: () => _openTracking(order.code),
                onHome: _enterHome,
              ),
              null => const _Splash(),
            },
            Screen.tracking => TrackingScreen(
              order: _store.trackedOrder,
              onBack: _back,
              onChat: () => _comingSoon('Conversar com o entregador'),
              onCall: () => _comingSoon('Ligar para o entregador'),
            ),
            Screen.orders => OrdersScreen(
              orders: _store.orders,
              group: _store.ordersGroup,
              onSelectGroup: _store.selectOrdersGroup,
              onLoad: _store.loadOrders,
              onOpen: _openOrder,
              onTrack: _openTracking,
              onReorder: _reorder,
              onOrderNow: () => _selectTab(NavTab.home),
            ),
            Screen.orderDetail => OrderDetailScreen(
              order: _store.openedOrder,
              onBack: _back,
              onReorder: () {
                final code = _store.openedOrder?.code;
                if (code != null) _reorder(code);
              },
            ),
          }),
        ),
      ),
    );
  }
}

// Tela de espera enquanto a sessão salva é verificada.
class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: CircularProgressIndicator(color: RangoColors.primary),
      ),
    );
  }
}
