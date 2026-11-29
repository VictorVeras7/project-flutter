import 'package:material_ui/material_ui.dart';

// Faixa do protótipo logo abaixo da barra de status, enquanto o app mostra as
// cópias locais. A barra de status fica na cor da tela, como no KMP.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  static const _background = Color(0xFF3A3A3F);
  static const _hintColor = Color(0xFFC7C7CC);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
        child: Semantics(
          container: true,
          liveRegion: true,
          child: Container(
            color: _background,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            child: const Row(
              spacing: 8,
              children: [
                Icon(Icons.cloud_off_rounded, size: 17, color: Colors.white),
                Text(
                  'Você está offline',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Expanded(
                  child: Text(
                    'Exibindo dados salvos no dispositivo.',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _hintColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
