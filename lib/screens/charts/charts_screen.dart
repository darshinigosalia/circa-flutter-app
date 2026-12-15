import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/cycle_type.dart';
import '../../models/pregnancy_outcome.dart';
import '../../services/storage_service.dart';
import '../../theme/colors.dart';
import '../common/components.dart';
import 'chart_tracker_models.dart';
import 'charts_cycles_tab.dart';
import 'charts_medications_tab.dart';
import 'charts_tracked_logs_tab.dart';

class ChartsScreen extends StatefulWidget {
  final StorageService storage;
  final ChartMode? modeOverride;
  final MenopausePlaceholderConfig? menopausePlaceholder;

  const ChartsScreen({
    super.key,
    required this.storage,
    this.modeOverride,
    this.menopausePlaceholder,
  });

  @override
  State<ChartsScreen> createState() => _ChartsScreenState();
}

class _ChartsScreenState extends State<ChartsScreen> {
  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.storage.profile;
    final chartMode =
        resolveChartMode(profile, override: widget.modeOverride);
    final isPregnant = chartMode == ChartMode.pregnancy;
    final isPostpartumOrRecovery =
        profile?.pregnancyOutcome == PregnancyOutcome.postpartum ||
            profile?.pregnancyOutcome == PregnancyOutcome.recovery;
    final isNoPeriods = profile?.cycleType == CycleType.noPeriods &&
        !isPregnant &&
        !isPostpartumOrRecovery;
    final hasMeds = widget.storage.getAllMedications().isNotEmpty;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isUpright = constraints.maxHeight > constraints.maxWidth;

        final trackedLogsView = ChartsTrackedLogsTab(
          storage: widget.storage,
          modeOverride: widget.modeOverride,
          isUprightFallback: isUpright,
          menopausePlaceholder: widget.menopausePlaceholder,
        );

        List<Tab> tabs = [];
        List<Widget> views = [];

        if (chartMode == ChartMode.menopause) {
          tabs = const [Tab(text: 'Tracked logs')];
          views = [trackedLogsView];
        } else if (isPregnant) {
          tabs = const [Tab(text: 'Tracked logs'), Tab(text: 'Medications')];
          views = [trackedLogsView, ChartsMedicationsTab(storage: widget.storage)];
        } else if (isNoPeriods || isPostpartumOrRecovery) {
          if (hasMeds || (profile?.trackMeds == true)) {
            tabs = const [Tab(text: 'Tracked logs'), Tab(text: 'Medications')];
            views = [trackedLogsView, ChartsMedicationsTab(storage: widget.storage)];
          } else {
            tabs = const [Tab(text: 'Tracked logs')];
            views = [trackedLogsView];
          }
        } else {
          tabs = const [Tab(text: 'Tracked logs'), Tab(text: 'Cycles')];
          views = [trackedLogsView, ChartsCyclesTab(storage: widget.storage)];
        }

        final Widget content = tabs.length == 1
            ? Scaffold(
                backgroundColor: CircaColors.warmCream,
                appBar: _buildAppBar(context),
                body: views[0],
              )
            : DefaultTabController(
                length: tabs.length,
                child: Scaffold(
                  backgroundColor: CircaColors.warmCream,
                  appBar: _buildAppBar(
                    context,
                    bottom: TabBar(
                      labelColor: CircaColors.brandSage,
                      unselectedLabelColor: CircaColors.muted,
                      indicatorColor: CircaColors.brandSage,
                      indicatorWeight: 3,
                      labelStyle: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                      tabs: tabs,
                    ),
                  ),
                  body: TabBarView(children: views),
                ),
              );

        if (isUpright) {
          return RotatedBox(
            quarterTurns: 1,
            child: content,
          );
        }
        return content;
      },
    );
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context, {
    PreferredSizeWidget? bottom,
  }) {
    return AppBar(
      backgroundColor: CircaColors.warmCream,
      elevation: 0,
      toolbarHeight: 46,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back, color: CircaColors.brandSage),
        onPressed: () => Navigator.pop(context),
      ),
      centerTitle: true,
      title: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircaLogo(size: 16, color: CircaColors.brandSage),
          SizedBox(width: 8),
          Text(
            'Charts',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: CircaColors.brandSage,
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.home_outlined, color: CircaColors.brandSage),
          onPressed: () =>
              Navigator.of(context).popUntil((route) => route.isFirst),
        ),
      ],
      bottom: bottom,
    );
  }
}
