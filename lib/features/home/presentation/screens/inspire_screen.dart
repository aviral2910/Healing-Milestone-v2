import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/widgets/shared_headers.dart';
import '../../../../shared/widgets/guest_auth_wall.dart';
import '../../../../shared/widgets/server_healing_loader.dart';
import '../../../auth/data/auth_provider.dart';
import '../../../milestone/presentation/providers/drafts_provider.dart';
import '../../../milestone/presentation/providers/post_creation_state.dart';
import '../../../posts/presentation/screens/post_screen.dart';
import '../../../posts/presentation/screens/recommended_swipe_screen.dart';
import '../../../awareness/presentation/screens/health_awareness_screen.dart';

class InspireScreen extends ConsumerStatefulWidget {
  final ScrollController timelineScrollController;
  final ScrollController forYouScrollController;
  final ScrollController awarenessScrollController;
  final VoidCallback onSearchTapped;
  final bool isActiveTab;

  const InspireScreen({
    Key? key,
    required this.timelineScrollController,
    required this.forYouScrollController,
    required this.awarenessScrollController,
    required this.onSearchTapped,
    this.isActiveTab = true,
  }) : super(key: key);

  @override
  ConsumerState<InspireScreen> createState() => _InspireScreenState();
}

class _InspireScreenState extends ConsumerState<InspireScreen>
    with SingleTickerProviderStateMixin {
  late TabController _topTabController;
  late ScrollController _outerScrollController;
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _topTabController = TabController(length: 3, vsync: this, initialIndex: 0);
    _outerScrollController = ScrollController();

    _currentIndex = _topTabController.index;
    _topTabController.addListener(() {
      if (_currentIndex != _topTabController.index) {
        if (!_topTabController.indexIsChanging &&
            _topTabController.index != _topTabController.animation?.value) {
          // Swipe in progress, do nothing yet
          return;
        }
        setState(() {
          _currentIndex = _topTabController.index;
        });
      }
    });
  }

  @override
  void dispose() {
    _topTabController.dispose();
    _outerScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final hairline = theme.colorScheme.onSurface.withValues(
      alpha: isDark ? 0.09 : 0.07,
    );
    final isAuthenticated = ref.watch(
      authProvider.select((s) => s.value?.status == AuthStatus.authenticated),
    );
    final hasAuthError = ref.watch(
      authProvider.select((s) => s.hasError),
    );
    final hasDrafts = isAuthenticated &&
        ref.watch(draftsProvider.select((drafts) => drafts.isNotEmpty));

    void handleCreateStory() {
      if (!isAuthenticated) {
        context.push(AppRoutes.login);
        return;
      }
      ref.read(postCreationControllerProvider.notifier).reset();
      context.push(AppRoutes.create);
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        bottom: false,
        child: NestedScrollView(
          controller: _outerScrollController,
          headerSliverBuilder: (context, innerBoxIsScrolled) {
            return [
              CommonSliverAppBar(
                isHeroEnabled: widget.isActiveTab,
                onSearchTapped: widget.onSearchTapped,
                onCreateStoryTapped: handleCreateStory,
                hasDrafts: hasDrafts,
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _TabBarDelegate(
                  TabBar(
                    controller: _topTabController,
                    indicatorColor: primary,
                    indicatorWeight: 2.5,
                    indicatorSize: TabBarIndicatorSize.label,
                    labelColor: primary,
                    unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
                    labelStyle: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                    unselectedLabelStyle: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                    dividerColor: Colors.transparent,
                    tabs: const [
                      Tab(text: 'For You'),
                      Tab(text: 'Following'),
                      Tab(text: 'Awareness'),
                    ],
                  ),
                  theme.scaffoldBackgroundColor,
                  hairline,
                ),
              ),
            ];
          },
          body: TabBarView(
            controller: _topTabController,
            children: [
              Container(
                key: const Key('for_you_tab'),
                child: RecommendedSwipeScreen(
                  isActiveTab:
                      widget.isActiveTab && _topTabController.index == 0,
                  onSearchTapped: widget.onSearchTapped,
                ),
              ),
              Container(
                key: const Key('following_tab'),
                child: hasAuthError
                    ? const ServerHealingLoader()
                    : isAuthenticated
                    ? PostScreen(
                        isActiveTab:
                            widget.isActiveTab && _topTabController.index == 1,
                        onSearchTapped: widget.onSearchTapped,
                        onExploreForYou: () => _topTabController.animateTo(0),
                      )
                    : const GuestAuthWallWidget(
                        title: 'Follow Inspiring Stories',
                        subtitle:
                            'Create an account to follow community members and see their stories here.',
                      ),
              ),
              Container(
                key: const Key('awareness_tab'),
                child: HealthAwarenessScreen(
                  isActiveTab:
                      widget.isActiveTab && _topTabController.index == 2,
                  onSearchTapped: widget.onSearchTapped,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar _tabBar;
  final Color backgroundColor;
  final Color hairline;

  _TabBarDelegate(this._tabBar, this.backgroundColor, this.hairline);

  @override
  double get minExtent => _tabBar.preferredSize.height + 1;
  @override
  double get maxExtent => _tabBar.preferredSize.height + 1;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border(bottom: BorderSide(color: hairline)),
      ),
      child: _tabBar,
    );
  }

  @override
  bool shouldRebuild(_TabBarDelegate oldDelegate) {
    return oldDelegate._tabBar != _tabBar ||
        oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.hairline != hairline;
  }
}
