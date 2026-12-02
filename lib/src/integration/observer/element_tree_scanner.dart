part of '../monitor_navigator_observer.dart';

/// Dò cây widget: tiêu đề màn (AppBar / text nổi bật), tab đang chọn, tiêu
/// đề tab, phần tử offstage… Tách khỏi observer (chỉ còn lo điều hướng).
abstract final class _ElementTreeScanner {
  static bool _isMatchingContentRoute(ModalRoute<dynamic>? route) {
    if (route == null || route is PopupRoute) return false;
    if (MonitorNavigatorObserver.isMonitorRoute(route)) return false;
    final routeName = route.settings.name;
    if (routeName == MonitorConstants.dashboardRoute) return false;
    if (route.isCurrent) return true;
    if (routeName == null || routeName.isEmpty) return false;

    final cleanContent = MonitorNavigatorObserver._stripRouteTitle(
      MonitorNavigatorObserver._currentContentRoute,
    );
    return cleanContent == routeName || cleanContent.startsWith('$routeName/');
  }

  static String? _extractTextFromElement(Element root) {
    final widget = root.widget;
    if (widget is Text) {
      final data = widget.data;
      if (data != null && data.trim().isNotEmpty) {
        return data.trim();
      }
      final span = widget.textSpan;
      if (span != null) {
        final plain = span.toPlainText().trim();
        if (plain.isNotEmpty) return plain;
      }
    }
    if (widget is RichText) {
      final plainText = widget.text.toPlainText().trim();
      if (plainText.isNotEmpty) {
        return plainText;
      }
    }
    String? found;
    root.visitChildren((child) {
      if (found != null) return;
      if (_isElementOffstage(child)) return;
      // Skip action buttons / icon buttons when extracting title text from an AppBar
      final childWidget = child.widget;
      if (childWidget is IconButton ||
          childWidget is TextButton ||
          childWidget is ElevatedButton ||
          childWidget is OutlinedButton ||
          childWidget is PopupMenuButton) {
        return;
      }
      found = _extractTextFromElement(child);
    });
    return found;
  }

  static Element? _findElementForWidget(Element root, Widget target) {
    if (root.widget == target) return root;
    Element? found;
    root.visitChildren((child) {
      if (found != null) return;
      found = _findElementForWidget(child, target);
    });
    return found;
  }

  static String? _extractTabItemTitle(
    dynamic item, {
    Element? bottomBarElement,
    int? itemIndex,
    int? totalItems,
  }) {
    String? rawTitle;

    // 1. Check common string properties on tab data models / BottomNavigationBarItem / Tab
    for (final getter in <dynamic Function(dynamic)>[
      (it) => it.title,
      (it) => it.label,
      (it) => it.text,
      (it) => it.headerTitle,
      (it) => it.name,
      (it) => it.tooltip,
    ]) {
      try {
        final dynamic val = getter(item);
        if (val is String && val.trim().isNotEmpty) {
          final candidate = val.trim();
          if (!MonitorNavigatorObserver._looksLikeRawLocalizationKey(
            candidate,
          )) {
            rawTitle = candidate;
            break;
          }
          rawTitle ??= candidate;
        } else if (val is Widget && bottomBarElement != null) {
          final el = _findElementForWidget(bottomBarElement, val);
          if (el != null) {
            final t = _extractTextFromElement(el);
            if (t != null && t.isNotEmpty) {
              rawTitle = t;
              break;
            }
          }
        }
      } catch (_) {}
    }

    // 2. If item itself or item.child is a Widget, extract its rendered Text
    if ((rawTitle == null ||
            MonitorNavigatorObserver._looksLikeRawLocalizationKey(rawTitle)) &&
        bottomBarElement != null) {
      try {
        final dynamic childWidget = item is Widget ? item : item.child;
        if (childWidget is Widget) {
          final el = _findElementForWidget(bottomBarElement, childWidget);
          if (el != null) {
            final t = _extractTextFromElement(el);
            if (t != null && t.isNotEmpty) {
              rawTitle = t;
            }
          }
        }
      } catch (_) {}
    }

    // 3. If property held an untranslated key (or no string property), read the
    // rendered Text widget directly from the bottomBarElement at itemIndex.
    // Because Flutter's Element tree always holds the post-translation rendered Text
    // (whether translated via .tr, AppLocalizations.of(context), easy_localization, etc.),
    // this works automatically with zero host-app configuration.
    if ((rawTitle == null ||
            MonitorNavigatorObserver._looksLikeRawLocalizationKey(rawTitle)) &&
        bottomBarElement != null &&
        itemIndex != null) {
      final renderedTexts = <String>[];
      final badgeRegex = RegExp(r'^\d+\+?$');
      void collectBarTexts(Element el) {
        if (_isElementOffstage(el)) return;
        final w = el.widget;
        if (w is Text) {
          final t = (w.data ?? w.textSpan?.toPlainText() ?? '').trim();
          if (t.isNotEmpty && !badgeRegex.hasMatch(t)) {
            renderedTexts.add(t);
          }
          return;
        }
        if (w is RichText) {
          final t = w.text.toPlainText().trim();
          if (t.isNotEmpty && !badgeRegex.hasMatch(t)) {
            renderedTexts.add(t);
          }
          return;
        }
        el.visitChildren(collectBarTexts);
      }

      try {
        bottomBarElement.visitChildren(collectBarTexts);
        if (itemIndex >= 0 &&
            itemIndex < renderedTexts.length &&
            (totalItems == null || renderedTexts.length == totalItems)) {
          rawTitle = renderedTexts[itemIndex];
        }
      } catch (_) {}
    }

    if (rawTitle == null || rawTitle.isEmpty) return null;
    final translated = MonitorNavigatorObserver._translateIfNeeded(rawTitle);
    return translated;
  }

  static String _resolveNestedTabRoute(String baseRoute, {int? overrideIndex}) {
    final nav = MonitorNavigatorObserver.navigatorState;
    if (nav == null) return baseRoute;

    dynamic foundBottomBarWidget;
    Element? bottomBarElement;

    if (MonitorNavigatorObserver._cachedBottomBarElement != null &&
        MonitorNavigatorObserver._cachedBottomBarElement!.mounted) {
      try {
        final dynamic w =
            MonitorNavigatorObserver._cachedBottomBarElement!.widget;
        final int? index = MonitorNavigatorObserver._extractTabIndex(w);
        if (index != null) {
          foundBottomBarWidget = w;
          bottomBarElement = MonitorNavigatorObserver._cachedBottomBarElement;
        }
      } catch (_) {}
      if (foundBottomBarWidget == null) {
        MonitorNavigatorObserver._cachedBottomBarElement = null;
        MonitorNavigatorObserver._lastKnownTabIndex = null;
      }
    }

    void visitor(Element element, int depth) {
      if (depth > 80) return;
      final widget = element.widget;

      if (widget is PageView && !_isElementOffstage(element)) {
        final route = _findModalRouteOf(element);
        if (_isMatchingContentRoute(route)) {
          MonitorNavigatorObserver._cachedPageViewElement = element;
        }
      }

      if (foundBottomBarWidget == null &&
          MonitorNavigatorObserver._mayBeTabBar(widget)) {
        try {
          final dynamic w = widget;
          final int? index = MonitorNavigatorObserver._extractTabIndex(w);
          if (index != null) {
            final route = _findModalRouteOf(element);
            if (_isMatchingContentRoute(route) &&
                !_isElementOffstage(element)) {
              final list = MonitorNavigatorObserver._extractTabItems(w);
              if (list != null) {
                foundBottomBarWidget = widget;
                bottomBarElement = element;
                MonitorNavigatorObserver._cachedBottomBarElement = element;
              }
            }
          }
        } catch (_) {}
      }

      if (foundBottomBarWidget != null &&
          MonitorNavigatorObserver._cachedPageViewElement != null) {
        return;
      }

      // Prune subtrees that cannot contain a navigation bar or PageView
      if (widget is ListView ||
          widget is GridView ||
          widget is CustomScrollView ||
          widget is SingleChildScrollView ||
          widget is ListTile ||
          widget is Card ||
          widget is Text ||
          widget is RichText ||
          widget is Icon ||
          widget is Image) {
        return;
      }

      if (widget is Scrollable &&
          widget.axisDirection != AxisDirection.right &&
          widget.axisDirection != AxisDirection.left) {
        return;
      }

      element.visitChildren((child) {
        visitor(child, depth + 1);
      });
    }

    if (foundBottomBarWidget == null ||
        (MonitorNavigatorObserver._cachedPageViewElement == null ||
            !MonitorNavigatorObserver._cachedPageViewElement!.mounted)) {
      MonitorNavigatorObserver._searchedBottomBarForCurrentRoute = true;
      try {
        nav.context.visitChildElements((element) {
          visitor(element, 0);
        });
      } catch (_) {}
    }

    if (foundBottomBarWidget != null) {
      try {
        final dynamic w = foundBottomBarWidget;
        final list = MonitorNavigatorObserver._extractTabItems(w);
        if (list == null) return baseRoute;

        int? currentIndex =
            overrideIndex ??
            MonitorNavigatorObserver._extractPageViewIndex() ??
            MonitorNavigatorObserver._extractTabIndex(w);
        if (currentIndex != null &&
            (currentIndex < 0 || currentIndex >= list.length)) {
          currentIndex = MonitorNavigatorObserver._extractTabIndex(w);
        }

        if (currentIndex != null &&
            currentIndex >= 0 &&
            currentIndex < list.length) {
          MonitorNavigatorObserver._lastKnownTabIndex = currentIndex;
          final dynamic item = list.elementAt(currentIndex);

          // 1. Get route segment identifier dynamically
          String? tabName;
          try {
            final dynamic tabEnum = item.tabEnum;
            if (tabEnum != null) {
              tabName = tabEnum.toString().split('.').last;
            }
          } catch (_) {}
          if (tabName == null || tabName.isEmpty) {
            try {
              final dynamic r = item.route ?? item.key;
              if (r is String && r.trim().isNotEmpty) {
                tabName = r.trim().replaceAll('/', '');
              }
            } catch (_) {}
          }
          tabName ??= 'tab_$currentIndex';

          // 2. Extract the translated human-readable title of the selected tab item
          final extractedTabTitle = _extractTabItemTitle(
            item,
            bottomBarElement: bottomBarElement,
            itemIndex: currentIndex,
            totalItems: list.length,
          );

          MonitorNavigatorObserver._lastResolvedTabName = tabName;
          MonitorNavigatorObserver._lastTabTitle = extractedTabTitle;

          // 3. Normalize baseRoute: strip any existing /tabName suffix
          String existingHashTitle = '';
          String cleanBase = baseRoute;
          if (cleanBase.contains('#')) {
            final parts = cleanBase.split('#');
            cleanBase = parts.first;
            existingHashTitle = parts.sublist(1).join('#');
          }

          String? previousTabName;
          int loopIndex = 0;
          for (final dynamic it in list) {
            String? itName;
            try {
              final dynamic te = it.tabEnum;
              if (te != null) {
                itName = te.toString().split('.').last;
              }
            } catch (_) {}
            if (itName == null || itName.isEmpty) {
              try {
                final dynamic r = it.route ?? it.key;
                if (r is String && r.trim().isNotEmpty) {
                  itName = r.trim().replaceAll('/', '');
                }
              } catch (_) {}
            }
            itName ??= 'tab_$loopIndex';

            if (itName.isNotEmpty && cleanBase.endsWith('/$itName')) {
              previousTabName = itName;
              cleanBase = cleanBase.substring(
                0,
                cleanBase.length - itName.length - 1,
              );
              break;
            }
            loopIndex++;
          }

          final String newTabBase = '$cleanBase/$tabName';
          // Priority:
          // 1. Confirmed AppBar title for this exact tab (e.g. "Lịch sử đơn hàng")
          // 2. Live translated BottomNavBar item title (e.g. "Tổng quan", "Đơn hàng", "Hóa đơn", "Cài đặt")
          // 3. Existing #title if we are still on the exact same tab
          // 4. Known customRouteNames entry
          String finalTitle = '';
          if (MonitorNavigatorObserver._confirmedAppBarTitles.containsKey(
            newTabBase,
          )) {
            finalTitle =
                MonitorNavigatorObserver._confirmedAppBarTitles[newTabBase]!;
          } else if (extractedTabTitle != null &&
              extractedTabTitle.isNotEmpty) {
            finalTitle = extractedTabTitle;
          } else if (previousTabName == tabName &&
              existingHashTitle.isNotEmpty) {
            finalTitle = existingHashTitle;
          } else if (MonitorController.customRouteNames.containsKey(
            newTabBase,
          )) {
            finalTitle = MonitorController.customRouteNames[newTabBase]!;
          }

          return finalTitle.isNotEmpty ? '$newTabBase#$finalTitle' : newTabBase;
        }
      } catch (_) {}
    }

    MonitorNavigatorObserver._lastResolvedTabName = null;
    MonitorNavigatorObserver._lastTabTitle = null;
    return baseRoute;
  }

  static bool _isElementOffstage(Element element) {
    final selfPd = element.renderObject?.parentData;
    if (selfPd is KeepAliveParentDataMixin && selfPd.keptAlive) {
      return true;
    }

    bool offstage = false;
    element.visitAncestorElements((ancestor) {
      final w = ancestor.widget;
      if (w is Offstage && w.offstage) {
        offstage = true;
        return false;
      }
      if (w is Visibility && !w.visible) {
        offstage = true;
        return false;
      }
      if (w is Opacity && w.opacity == 0.0) {
        offstage = true;
        return false;
      }
      final pd = ancestor.renderObject?.parentData;
      if (pd is KeepAliveParentDataMixin && pd.keptAlive) {
        offstage = true;
        return false;
      }
      if (pd is SliverMultiBoxAdaptorParentData && pd.index != null) {
        int? enclosingPageIdx;
        ancestor.visitAncestorElements((pvAncestor) {
          final pvWidget = pvAncestor.widget;
          if (pvWidget is PageView) {
            try {
              if (pvWidget.controller != null &&
                  pvWidget.controller!.hasClients) {
                enclosingPageIdx = pvWidget.controller!.page?.round();
              } else if (pvWidget.controller != null) {
                enclosingPageIdx = pvWidget.controller!.initialPage;
              }
            } catch (_) {}
            return false;
          }
          return true;
        });
        if (enclosingPageIdx != null && pd.index != enclosingPageIdx) {
          offstage = true;
          return false;
        }
      }
      return true;
    });
    if (offstage) return true;

    // Filter out kept-alive pages in PageView/TabBarView that are rendered off-screen
    try {
      final renderObject = element.renderObject;
      if (renderObject is RenderBox && renderObject.attached) {
        if (!renderObject.hasSize || renderObject.size.isEmpty) return true;
        final position = renderObject.localToGlobal(Offset.zero);
        final bounds = position & renderObject.size;

        Size? screenSize;
        element.visitAncestorElements((ancestor) {
          final w = ancestor.widget;
          if (w is MediaQuery) {
            screenSize = w.data.size;
            return false;
          }
          return true;
        });

        if (screenSize != null) {
          // Shrink rect slightly by 2px so adjacent PageView pages touching at x == width are excluded
          final screenRect = Rect.fromLTWH(
            2.0,
            2.0,
            (screenSize!.width - 4.0).clamp(1.0, double.infinity),
            (screenSize!.height - 4.0).clamp(1.0, double.infinity),
          );
          if (!bounds.overlaps(screenRect)) {
            return true;
          }
        }
      }
    } catch (_) {}

    return false;
  }

  static String? _findActiveAppBarTitle() => _findScreenTitle();

  static String? _findScreenTitle({Route<dynamic>? targetRoute}) {
    final nav = MonitorNavigatorObserver.navigatorState;
    if (nav == null) return null;

    String? foundTitle;
    String? fallbackTitle;

    bool isRouteEligible(ModalRoute<dynamic>? route) {
      if (route == null || MonitorNavigatorObserver.isMonitorRoute(route)) {
        return false;
      }
      if (targetRoute != null) {
        return route == targetRoute;
      }
      return _isMatchingContentRoute(route);
    }

    void recordCandidateTitle(String? candidate, {required bool isPrimary}) {
      if (candidate == null) return;
      final translated = MonitorNavigatorObserver._translateIfNeeded(candidate);
      if (translated.isEmpty) return;

      if (isPrimary &&
          !MonitorNavigatorObserver._looksLikeRawLocalizationKey(translated)) {
        foundTitle ??= translated;
      } else {
        if (fallbackTitle == null ||
            (MonitorNavigatorObserver._looksLikeRawLocalizationKey(
                  fallbackTitle!,
                ) &&
                !MonitorNavigatorObserver._looksLikeRawLocalizationKey(
                  translated,
                ))) {
          fallbackTitle = translated;
        }
      }
    }

    void visitor(
      Element element,
      int depth, {
      bool insidePageView = false,
      int? activePageViewIndex,
    }) {
      if (foundTitle != null) return;
      if (depth > 120) return;

      final ro = element.renderObject;
      if (ro != null) {
        final pd = ro.parentData;
        if (pd is KeepAliveParentDataMixin && pd.keptAlive) {
          return;
        }
        if (activePageViewIndex != null &&
            pd is SliverMultiBoxAdaptorParentData &&
            pd.index != null &&
            pd.index != activePageViewIndex) {
          return;
        }
      }

      final widget = element.widget;
      final typeStr = widget.runtimeType.toString();

      // 1. Standard Material AppBar / SliverAppBar / CupertinoNavigationBar
      if (widget is AppBar ||
          widget is SliverAppBar ||
          widget is CupertinoNavigationBar ||
          widget is CupertinoSliverNavigationBar) {
        final route = _findModalRouteOf(element);
        if (!isRouteEligible(route) || _isElementOffstage(element)) {
          return;
        }
        Widget? titleWidget;
        if (widget is AppBar) {
          titleWidget = widget.title;
        } else if (widget is SliverAppBar) {
          titleWidget = widget.title;
        } else if (widget is CupertinoNavigationBar) {
          titleWidget = widget.middle;
        } else if (widget is CupertinoSliverNavigationBar) {
          titleWidget = widget.largeTitle ?? widget.middle;
        }

        if (titleWidget != null) {
          final titleElement = _findElementForWidget(element, titleWidget);
          if (titleElement != null) {
            final text = _extractTextFromElement(titleElement);
            if (text != null && text.isNotEmpty) {
              recordCandidateTitle(text, isPrimary: true);
              if (foundTitle != null) return;
            }
          }
        }
      }

      // 2. Custom AppBar / Header / BottomSheetHeader (e.g. BaseAppBar, OrderPageAppBar, BottomSheetHeader)
      final isCustomAppBar =
          widget is PreferredSizeWidget ||
          typeStr.contains('AppBar') ||
          typeStr.endsWith('Header') ||
          typeStr == 'BottomSheetHeader';

      if (isCustomAppBar &&
          widget is! AppBar &&
          widget is! SliverAppBar &&
          widget is! TabBar) {
        final route = _findModalRouteOf(element);
        if (isRouteEligible(route) && !_isElementOffstage(element)) {
          // 2a. Check String property (title / headerTitle) as fallback
          try {
            final dynamic w = widget;
            String? propTitle;
            try {
              if (w.title is String) propTitle = w.title as String;
            } catch (_) {}
            if (propTitle == null || propTitle.isEmpty) {
              try {
                if (w.headerTitle is String) {
                  propTitle = w.headerTitle as String;
                }
              } catch (_) {}
            }
            if (propTitle != null && propTitle.trim().isNotEmpty) {
              recordCandidateTitle(propTitle, isPrimary: false);
            }
          } catch (_) {}

          // 2b. Traverse children of custom AppBar/Header first (may contain Material AppBar or rendered Text)
          element.visitChildren((child) {
            if (foundTitle != null) return;
            visitor(
              child,
              depth + 1,
              insidePageView: insidePageView,
              activePageViewIndex: activePageViewIndex,
            );
          });
          if (foundTitle != null) return;

          // 2c. If custom Header does not use Material AppBar (e.g. BottomSheetHeader),
          // extract the rendered Text directly from its subtree (which is already translated!).
          final renderedText = _extractTextFromElement(element);
          if (renderedText != null && renderedText.isNotEmpty) {
            recordCandidateTitle(renderedText, isPrimary: true);
            if (foundTitle != null) return;
          }
          return;
        }
      }

      // 3. Optimize Scaffold traversal:
      // If a Scaffold has an appBar, visit ONLY its appBar!
      // If a Scaffold has NO appBar (e.g. outer PageBuilderPage Scaffold wrapping a PageView,
      // or tablet AdaptiveMasterDetailScaffold), continue into its body!
      if (widget is Scaffold && !_isElementOffstage(element)) {
        final appBar = widget.appBar;
        if (appBar != null) {
          final appBarElement = _findElementForWidget(element, appBar);
          if (appBarElement != null) {
            visitor(
              appBarElement,
              depth + 1,
              insidePageView: insidePageView,
              activePageViewIndex: activePageViewIndex,
            );
            if (foundTitle != null) return;
          }
          return;
        }
      }

      // 4. Optimize IndexedStack: only visit the active index child!
      if (widget is IndexedStack) {
        final activeIdx = widget.index ?? 0;
        int currentIdx = 0;
        element.visitChildren((child) {
          if (currentIdx == activeIdx) {
            visitor(
              child,
              depth + 1,
              insidePageView: true,
              activePageViewIndex: activePageViewIndex,
            );
          }
          currentIdx++;
        });
        return;
      }

      final bool isPageContainer =
          insidePageView || widget is PageView || widget is TabBarView;
      int? nextActivePageViewIndex = activePageViewIndex;
      if (widget is PageView) {
        try {
          if (widget.controller != null && widget.controller!.hasClients) {
            nextActivePageViewIndex = widget.controller!.page?.round();
          } else if (widget.controller != null) {
            nextActivePageViewIndex = widget.controller!.initialPage;
          }
        } catch (_) {}
        nextActivePageViewIndex ??= MonitorNavigatorObserver._lastKnownTabIndex;
      }

      // 5. Prune vertical scrolling content lists & leaf widgets that cannot contain a screen AppBar.
      // IMPORTANT: Do NOT prune horizontal Scrollable inside PageView / TabBarView!
      if (widget is ListView ||
          widget is GridView ||
          widget is CustomScrollView ||
          widget is SingleChildScrollView ||
          widget is ListTile ||
          widget is Card ||
          widget is Text ||
          widget is RichText ||
          widget is Icon ||
          widget is Image) {
        return;
      }

      if (widget is Scrollable) {
        final isHorizontalPageScroll =
            isPageContainer &&
            (widget.axisDirection == AxisDirection.right ||
                widget.axisDirection == AxisDirection.left);
        if (!isHorizontalPageScroll) {
          return;
        }
      }

      // 6. Visit children:
      // - For Stack/Overlay, reverse order visits the topmost visual layer first.
      // - For Row/Column/Flex and other widgets, natural order (0..n-1) visits
      //   top headers and left Master panes (AdaptiveMasterDetailScaffold) first!
      if (widget is Stack || widget is Overlay) {
        final children = <Element>[];
        element.visitChildren(children.add);
        for (final child in children.reversed) {
          if (foundTitle != null) return;
          visitor(
            child,
            depth + 1,
            insidePageView: isPageContainer,
            activePageViewIndex: nextActivePageViewIndex,
          );
        }
      } else {
        element.visitChildren((child) {
          if (foundTitle != null) return;
          visitor(
            child,
            depth + 1,
            insidePageView: isPageContainer,
            activePageViewIndex: nextActivePageViewIndex,
          );
        });
      }
    }

    try {
      nav.context.visitChildElements((element) {
        visitor(element, 0);
      });
    } catch (_) {}

    return foundTitle ?? fallbackTitle;
  }

  static ModalRoute<dynamic>? _findModalRouteOf(Element element) {
    try {
      final route = ModalRoute.of(element);
      if (route != null) return route;
    } catch (_) {}
    ModalRoute<dynamic>? route;
    element.visitAncestorElements((ancestor) {
      final w = ancestor.widget;
      if (w is InheritedWidget) {
        try {
          final dynamic scope = w;
          final dynamic possibleRoute = scope.route;
          if (possibleRoute is ModalRoute) {
            route = possibleRoute;
            return false;
          }
        } catch (_) {}
      }
      return true;
    });
    return route;
  }
}
