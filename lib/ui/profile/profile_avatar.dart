import 'package:material_ui/material_ui.dart';

import '../../data/profile.dart';
import '../theme/rango_theme.dart';

// Avatar do Perfil e do Editar perfil: a foto do servidor ou as iniciais.
// Image.network baixa e guarda a foto em cache; foto nova vem com outro nome.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.profile,
    required this.size,
    required this.radius,
    required this.fontSize,
  });

  final Profile profile;
  final double size;
  final double radius;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final initials = Center(
      child: Text(
        profile.initials,
        style: TextStyle(
          color: colors.primary,
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    final url = profile.avatarUrl;

    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: RangoPalette.of(context).soft,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: colors.outline),
      ),
      child: url == null
          ? initials
          : Image.network(
              url,
              fit: BoxFit.cover,
              semanticLabel: 'Foto do perfil',
              // Enquanto baixa ou se falhar, ficam as iniciais.
              frameBuilder: (context, child, frame, sync) =>
                  frame == null && !sync ? initials : child,
              errorBuilder: (context, error, stack) => initials,
            ),
    );
  }
}
