import 'package:flutter/material.dart';

import 'package:fe/theme/app_icon_service.dart';
import 'package:fe/theme/app_palette.dart';
import 'package:fe/theme/look_controller.dart';
import 'package:fe/theme/theme_controller.dart';

import 'studentlab_ui.dart';

/// Scelta del modo, sopra i colori: Tutto coordinato · Marchio unito · Tutto separato.
class StudentLabLookModeBar extends StatelessWidget {
  const StudentLabLookModeBar({super.key});

  @override
  Widget build(BuildContext context) {
    final StudentLabLook look = StudentLabLook.instance;
    return ListenableBuilder(
      listenable: look,
      builder: (BuildContext context, _) {
        final p = context.palette;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
          Text('Come vuoi personalizzare', style: TextStyle(color: p.pureWhite, fontSize: 13, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (BuildContext context, BoxConstraints c) {
            final double w = c.maxWidth >= 620 ? (c.maxWidth - 16) / 3 : c.maxWidth;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: StudentLabLookMode.values
                  .map((StudentLabLookMode m) => SizedBox(
                        width: w,
                        child: SlChoiceTile(
                          title: m.label,
                          description: m.description,
                          selected: look.mode == m,
                          onTap: () => look.setMode(m),
                        ),
                      ))
                  .toList(),
            );
          }),
          const SizedBox(height: 16),
          Text('Colori', style: TextStyle(color: p.pureWhite, fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
        ]);
      },
    );
  }
}

/// Righe sotto i colori: mascotte, logo e icona, secondo il modo scelto.
class StudentLabLookRows extends StatelessWidget {
  const StudentLabLookRows({super.key});

  @override
  Widget build(BuildContext context) {
    final StudentLabLook look = StudentLabLook.instance;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[look, StudentLabThemeController.instance, StudentLabAppIcon.instance]),
      builder: (BuildContext context, _) {
        final p = context.palette;
        final bool iconSupported = StudentLabAppIcon.instance.isSupported;
        final String colorsLabel = StudentLabThemeController.instance.theme.label;
        final List<StudentLabLookVariant> themes = StudentLabLook.themeVariants;
        final List<StudentLabLookVariant> withSets = <StudentLabLookVariant>[
          ...StudentLabLook.iconSets,
          ...themes,
        ];

        final List<Widget> rows = <Widget>[];
        switch (look.mode) {
          case StudentLabLookMode.coordinated:
            rows.add(Text(
              'Mascotte, logo e icona seguono i colori ($colorsLabel). '
              'Scegli «Marchio unito» o «Tutto separato» per cambiarli a parte.',
              style: SlText.muted(p),
            ));
          case StudentLabLookMode.brand:
            rows.add(_VariantRow(
              title: 'Marchio · mascotte e logo insieme',
              followLabel: 'Come i colori',
              variants: themes,
              selected: look.mascotChoice,
              preview: StudentLabLook.mascotPreview,
              onPick: look.setMascot,
            ));
            if (iconSupported) {
              rows.add(_VariantRow(
                title: 'Icona sul telefono',
                followLabel: 'Come il marchio',
                variants: withSets,
                selected: look.iconChoice,
                preview: StudentLabLook.logoPreview,
                onPick: look.setIcon,
              ));
            }
          case StudentLabLookMode.separate:
            rows.add(_VariantRow(
              title: 'Mascotte',
              followLabel: 'Come i colori',
              variants: themes,
              selected: look.mascotChoice,
              preview: StudentLabLook.mascotPreview,
              onPick: look.setMascot,
            ));
            rows.add(_VariantRow(
              title: 'Logo',
              followLabel: 'Come i colori',
              variants: withSets,
              selected: look.logoChoice,
              preview: StudentLabLook.logoPreview,
              onPick: look.setLogo,
            ));
            if (iconSupported) {
              rows.add(_VariantRow(
                title: 'Icona sul telefono',
                followLabel: 'Come il logo',
                variants: withSets,
                selected: look.iconChoice,
                preview: StudentLabLook.logoPreview,
                onPick: look.setIcon,
              ));
            }
        }

        if (look.mode != StudentLabLookMode.coordinated && iconSupported && !StudentLabAppIcon.instance.enabled) {
          rows.add(Text(
            'L’icona scelta si usa quando attivi «Icona sul telefono» qui sotto.',
            style: SlText.muted(p).copyWith(fontSize: 11),
          ));
        }
        if (look.mode != StudentLabLookMode.coordinated && !iconSupported) {
          rows.add(Text(
            'Su questo dispositivo l’icona dell’app non si cambia da qui: sul computer si usa fe/tool/cambia_icona.sh.',
            style: SlText.muted(p).copyWith(fontSize: 11),
          ));
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (int i = 0; i < rows.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 14),
              rows[i],
            ],
          ],
        );
      },
    );
  }
}

class _VariantRow extends StatelessWidget {
  final String title;
  final String followLabel;
  final List<StudentLabLookVariant> variants;
  final String? selected;
  final String Function(String id) preview;
  final Future<void> Function(String? id) onPick;

  const _VariantRow({
    required this.title,
    required this.followLabel,
    required this.variants,
    required this.selected,
    required this.preview,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
      Text(title, style: TextStyle(color: p.pureWhite, fontSize: 15, fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      SizedBox(
        height: 104,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: variants.length + 1,
          separatorBuilder: (BuildContext context, int index) => const SizedBox(width: 8),
          itemBuilder: (BuildContext context, int index) {
            if (index == 0) {
              return _VariantTile(
                label: followLabel,
                selected: selected == null,
                onTap: () => onPick(null),
                child: Icon(Icons.link_rounded, color: p.skyBlue, size: 26),
              );
            }
            final StudentLabLookVariant v = variants[index - 1];
            return _VariantTile(
              label: v.isSet ? 'Set ${v.label}' : v.label,
              selected: selected == v.id,
              onTap: () => onPick(v.id),
              child: Image.asset(
                preview(v.id),
                width: 52,
                height: 52,
                fit: BoxFit.cover,
                errorBuilder: (BuildContext context, Object error, StackTrace? stack) =>
                    Container(width: 52, height: 52, color: v.isSet ? p.adminCoral : p.brandNightBlue),
              ),
            );
          },
        ),
      ),
    ]);
  }
}

class _VariantTile extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  const _VariantTile({required this.label, required this.selected, required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: p.darkElegance,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? p.skyBlue : p.pureWhite.withValues(alpha: 0.12),
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: 84,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
              child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
                SizedBox(
                  width: 52,
                  height: 52,
                  child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Center(child: child)),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? p.pureWhite : p.pureWhite.withValues(alpha: 0.78),
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
