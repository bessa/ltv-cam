/*
 * FLauncher
 * Copyright (C) 2021  Étienne Fesser
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */


import 'package:flauncher/actions.dart';
import 'package:flauncher/custom_traversal_policy.dart';
import 'package:flauncher/providers/apps_service.dart';
import 'package:flauncher/providers/launcher_state.dart';
import 'package:flauncher/providers/wallpaper_service.dart';
import 'package:flauncher/widgets/apps_grid.dart';
import 'package:flauncher/widgets/live_camera_background.dart';
import 'package:flauncher/widgets/category_row.dart';
import 'package:flauncher/widgets/launcher_alternative_view.dart';
import 'package:flauncher/widgets/focus_aware_app_bar.dart';
import 'package:flauncher/widgets/clock_overlay.dart';
import 'package:flauncher/widgets/idle_dimmer.dart';
import 'package:flauncher/widgets/settings_tile_card.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flauncher/widgets/continue_watching_row.dart';
import 'package:flauncher/providers/watch_next_service.dart';
import 'package:flauncher/providers/settings_service.dart';
import 'package:flauncher/l10n/app_localizations.dart';

import 'models/category.dart';

class FLauncher extends StatefulWidget {
  const FLauncher({super.key});

  @override
  State<FLauncher> createState() => _FLauncherState();
}

class _FLauncherState extends State<FLauncher> {
  final GlobalKey<FocusAwareAppBarState> _appBarKey = GlobalKey();

  @override
  Widget build(BuildContext context) => Actions(
    actions: <Type, Action<Intent>>{
      MoveFocusToSettingsIntent: CallbackAction<MoveFocusToSettingsIntent>(
        onInvoke: (_) => _appBarKey.currentState?.focusSettings(),
      ),
    },
    child: FocusTraversalGroup(
      policy: RowByRowTraversalPolicy(),
      child: Stack(
        children: [
          RepaintBoundary(
            // Flutter won't raster-cache a plain gradient on its own; this hint keeps the background between frames.
            child: CustomPaint(
              isComplex: true,
              painter: const _NoPainter(),
              child: Selector<SettingsService, String?>(
                selector: (_, settings) => settings.liveBackgroundEnabled ? settings.liveBackgroundUrl : null,
                builder: (_, liveUrl, __) => Consumer<WallpaperService>(
                  builder: (_, wallpaperService, __) => _wallpaper(context, wallpaperService, liveUrl)
                ),
              ),
            ),
          ),
          Consumer<LauncherState>(
            builder: (_, state, child) => Visibility(
              child: child!,
              replacement: const Center(
                child: AlternativeLauncherView()
              ),
              visible: state.launcherVisible
            ),
            child: Stack(children: [
            Scaffold(
              backgroundColor: Colors.transparent,
              appBar: FocusAwareAppBar(key: _appBarKey, height: _appBarHeight(context)),
              body: IdleDimmer(
                child: Consumer<AppsService>(
                  builder: (context, appsService, _) {
                    if (appsService.initialized) {
                      return Selector<WatchNextService, bool>(
                        selector: (_, watchNext) => watchNext.programs.isNotEmpty,
                        builder: (context, hasContinuingPrograms, _) =>
                            Selector<SettingsService, ({bool show, int order})>(
                              selector: (_, settings) => (
                                show: settings.showContinueWatching,
                                order: settings.continueWatchingOrder,
                              ),
                              builder: (context, cwSettings, _) =>
                                  // Lazy: only sections near the viewport are
                                  // built. cacheExtent keeps the next row laid
                                  // out so D-pad up/down can find it.
                                  _sectionsView(
                                      appsService.launcherSections,
                                      continueWatchingActive:
                                          cwSettings.show &&
                                          hasContinuingPrograms,
                                      continueWatchingOrder:
                                          cwSettings.order),
                            ),
                    );
                    }
                    else {
                      return _emptyState(context);
                    }
                  }
                )
              )
            ),
            const Positioned.fill(child: ClockOverlay()),
            ])
          )
        ]
      )
    ),
  );

  /// Camera fork: places the sections at the top (upstream), at the bottom,
  /// or in a column on the left or right, leaving the rest to the background.
  /// Camera fork: the status bar grows to fit a large clock kept in it.
  double _appBarHeight(BuildContext context) {
    final (position, size) = context.select<SettingsService, (String, int)>((s) => (s.clockPosition, s.clockSize));
    if (position != CLOCK_POSITION_STATUS_BAR) return 36;
    return size + 18.0 < 36 ? 36 : size + 18.0;
  }

  Widget _sectionsView(
    List<LauncherSection> sections, {
    required bool continueWatchingActive,
    required int continueWatchingOrder,
  }) => Selector<SettingsService, (String, int, int)>(
    selector: (_, settings) => (settings.homeLayout, settings.homeColumnWidth, settings.appIconScale),
    builder: (context, layout, _) {
      final (mode, widthPercent, iconScale) = layout;
      final column = mode == HOME_LAYOUT_LEFT || mode == HOME_LAYOUT_RIGHT;
      final bottom = mode == HOME_LAYOUT_BOTTOM;
      final children = _sections(sections,
          continueWatchingActive: continueWatchingActive,
          continueWatchingOrder: continueWatchingOrder,
          column: column,
          singleRow: bottom,
          iconScale: iconScale);
      // Lazy: only sections near the viewport are built. cacheExtent keeps
      // the next row laid out so D-pad up/down can find it.
      final Widget list = ListView(
        physics: const ClampingScrollPhysics(),
        // Inset inside the list, not around it: the list clips at its
        // edge and would cut the focused tile's shadow.
        padding: EdgeInsets.fromLTRB(16, 8, 16, bottom ? 24 : 0),
        cacheExtent: 400,
        // Bottom: a reversed list anchors its end to the bottom edge; the
        // children are reversed too, so they still read top to bottom.
        reverse: bottom,
        children: bottom ? children.reversed.toList() : children,
      );
      if (!column) return list;
      return Align(
        alignment: mode == HOME_LAYOUT_LEFT ? Alignment.centerLeft : Alignment.centerRight,
        child: FractionallySizedBox(widthFactor: widthPercent / 100, child: list),
      );
    },
  );

  List<Widget> _sections(
    List<LauncherSection> sections, {
    bool continueWatchingActive = false,
    int continueWatchingOrder = 0,
    bool column = false,
    bool singleRow = false,
    int iconScale = 100,
  }) {
    List<Widget> children = [];
    bool firstCategoryFound = false;
    bool cwInserted = false;

    int sectionIdx = 0;
    for (var section in sections) {
      if (continueWatchingActive && !cwInserted && sectionIdx == continueWatchingOrder) {
        final bool isFirstSection = !firstCategoryFound;
        children.add(ContinueWatchingRow(isFirstSection: isFirstSection));
        cwInserted = true;
        firstCategoryFound = true;
      }

      final Key sectionKey = Key(section.id.toString());

      if (section is LauncherSpacer) {
        children.add(SizedBox(key: sectionKey, height: section.height.toDouble()));
        sectionIdx++;
        continue;
      }

      Category category = section as Category;
      Widget categoryWidget;

      // Pass isFirstSection only to the first category found
      bool isFirstSection = !firstCategoryFound;
      if (isFirstSection) firstCategoryFound = true;

      // Column: one card wide grid. Bottom: one horizontally scrolling line per category.
      switch (column ? CategoryType.grid : singleRow ? CategoryType.row : category.type) {
        case CategoryType.row:
          categoryWidget = CategoryRow(
              key: sectionKey,
              category: category,
              applications: category.applications,
              isFirstSection: isFirstSection,
              iconScale: iconScale,
          );
          break;
        case CategoryType.grid:
          categoryWidget = AppsGrid(
              key: sectionKey,
              category: category,
              applications: category.applications,
              isFirstSection: isFirstSection,
              columnsOverride: column ? 1 : null,
              iconScale: iconScale,
          );
          break;
      }

      children.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: categoryWidget
      ));
      sectionIdx++;
    }

    if (continueWatchingActive && !cwInserted) {
      final bool isFirstSection = !firstCategoryFound;
      children.add(ContinueWatchingRow(isFirstSection: isFirstSection));
      cwInserted = true;
      firstCategoryFound = true;
    }

    // Camera fork: settings reachable from the app list (status bar can be hidden).
    children.add(Padding(
      key: const Key("ltv_settings_card"),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: column
          ? const Padding(padding: EdgeInsets.all(8), child: SettingsTileCard())
          : Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: SettingsTileCard(height: Category.RowHeight * iconScale / 100 - 16),
              ),
            ),
    ));

    return children;
  }

  Widget _wallpaper(BuildContext context, WallpaperService wallpaperService, String? liveUrl) {
    Widget background;
    if (wallpaperService.wallpaper != null) {
      final physicalSize = MediaQuery.sizeOf(context);
      background = Image(
        image: wallpaperService.wallpaper!,
        key: Key("background_${wallpaperService.version}"),
        fit: BoxFit.cover,
        height: physicalSize.height,
        width: physicalSize.width
      );
    }
    else {
      background = Container(key: const Key("background"), decoration: BoxDecoration(gradient: wallpaperService.gradient.gradient));
    }

    if (liveUrl != null && liveUrl.trim().isNotEmpty) {
      // The wallpaper stays underneath until the first frame, and whenever the camera drops.
      background = LiveCameraBackground(url: liveUrl, fallback: background);
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        background,
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withOpacity(0.35),
                Colors.black.withOpacity(0.15),
                Colors.black.withOpacity(0.45),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _emptyState(BuildContext context) {
    AppLocalizations localizations = AppLocalizations.of(context)!;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(localizations.loading, style: Theme.of(context).textTheme.titleLarge),
        ],
      ),
    );
  }
}

class _NoPainter extends CustomPainter {
  const _NoPainter();

  @override
  void paint(Canvas canvas, Size size) {}

  @override
  bool shouldRepaint(_NoPainter oldDelegate) => false;
}
