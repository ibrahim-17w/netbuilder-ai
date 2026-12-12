import 'package:flutter/material.dart';

import '../services/settings_service.dart';

/// What changed in each release. Newest first. Shown in the changelog card
/// and reusable as the tour's "what's new" page. One entry per version -
/// keep it to the things a user would actually notice.
const List<({String version, String date, List<String> changes})>
kChangelogEntries = [
  (
    version: '1.3.1',
    date: 'December 2026',
    changes: [
      'Device terminals answer like Packet Tracer: full show-command '
          'set with abbreviations (show ip interface brief, show vlan '
          'brief, show cdp neighbors, show mac address-table, '
          'spanning-tree, traceroute), hostname and ip address in '
          'config mode, ipconfig /all /release /renew on hosts, and '
          'ASA-flavoured firewall commands',
      'Ping checks are conclusive when the saved file proves them: '
          'same-subnet and routed paths with up interfaces, matching '
          'VLANs and no ICMP deny read reachable; shutdown, VLAN '
          'mismatch, missing routes and ACL denies read blocked with '
          'the reason; inconclusive is reserved for missing evidence',
      'Newly placed devices can be cabled immediately (their saved '
          'ports are named canonically), interface rows show their '
          'names and state, and a Blank canvas entry starts an empty '
          'workspace from the library or the action search',
    ],
  ),
  (
    version: '1.3.0',
    date: 'December 2026',
    changes: [
      'The preview is a Packet Tracer workspace: tap a device for its '
          'panel (interfaces, generated CLI with plain-English guide, '
          'Ask NetBuilder), link-state lights on every cable, and a '
          'bottom palette with device categories, specific models and '
          'the cable toolbar',
      'Type at the devices: routers and switches answer show/ping '
          'commands from the plan, hosts answer ipconfig and ping - '
          'and ip address changes in the CLI update the plan',
      'Simulation flies a packet along each hop with a PT-style events '
          'list; add notes and rectangles to the canvas, drag devices '
          'and cables from the palette, practise a fault on your own '
          'network, and watch Packet Tracer live in the mirror panel',
      'Arabic interface language for the shell, Memory and Settings, '
          'a progress dashboard across all your labs and exams, a printable '
          'HTML engineering report, and spelling fixes mined on-device',
    ],
  ),
  (
    version: '1.2.2',
    date: 'December 2026',
    changes: [
      'Bigger labs build offline: up to 120 devices, with a one-tap trim '
          'when a plan is over the limit instead of a dead end',
      'Layout picker is grouped by family (hierarchical, flat, fabric, '
          'places) and opens instantly - no more freeze',
      'Cables are drawn Packet-Tracer style, and you can pick the cable '
          'type (and serial clocking end) per link in the preview',
      'Arabic understanding: spelled, dual and compound counts, code '
          'requests declined in Arabic, and fully Arabic lab lines',
      'Clarification remembers your corrections and does not re-ask '
          'answered questions; "make them N devices" sets the total',
      'Twelve new fault playbooks (BGP dampening, IP SLA tracking, '
          'storm control, PVLAN, keepalives and more), password-'
          'encrypted memory backups, and opt-in crash reports',
    ],
  ),
  (
    version: '1.2.1',
    date: 'December 2026',
    changes: [
      'Offline networking chat handles more English typos, shorthand, and '
          'follow-up questions for VLAN, DHCP, gateway, and OSPF troubleshooting',
      'Open .pkt files in the topology viewer, inspect and move devices, '
          'and check likely ping paths from the saved configuration',
      'Chat and file analysis fit better on smaller screens',
    ],
  ),
  (
    version: '1.2.0',
    date: 'November 2026',
    changes: [
      'Graded Packet Tracer labs and guided troubleshooting (VLAN trunk, '
          'DHCP relay, and OSPF faults) with saved before/after repair cases',
      'Timed bilingual CCNA & ENCOR practice exams and study pack with '
          'targeted review for missed topics',
      'Offline senior networking engineer: 95 diagnostic playbooks, 71 fact '
          'sets, 161 topics, fault triage, syslog decoding, and natural '
          'English understanding',
      'On-device .pkt capture analysis on phones and desktop, verified file '
          'viewer with Packet Tracer compatibility report, and 8 newly '
          'harvested hardware variants',
      'Read-only IOS configuration and command-output review in Analyze and fix',
      'Strict fail-closed ping verification (UNPROVEN, TIMEOUT, CANCELLED, '
          'and partial loss) plus local-only training export',
    ],
  ),
  (
    version: '1.1.0',
    date: 'November 2026',
    changes: [
      'A named lab keeps its name: "lab named release-validation" now names '
          'the plan and the file it builds',
      'The .pkt builder no longer drops a cableable device out of the '
          'Physical Workspace, which made Packet Tracer refuse some saves',
      'A lab whose routers chain more than one hop away builds again: '
          '4+ router chains used to stop while writing routes',
      'Digits inside a password no longer count as devices: "password Net@99" '
          'used to plan ninety-nine servers',
      'A correction keeps the rest of the lab: "not 99 servers 3 servers" '
          'changes the server count and leaves your PCs, switches and routers '
          'alone instead of re-planning a five-device network',
      'An answer to an old question can no longer swallow your message: a '
          'correction you type is planned even while an outdated question is '
          'still on screen',
      'Explicit server roles stay on the server the brief names '
          '("DHCP on SRV1, DNS on SRV2")',
      'Unsupported service requests (DHCP failover, Active Directory) are '
          'named as unsupported instead of quietly planned',
      'A phone composer that fits: Return adds a line, suggestions step '
          'aside for the keyboard, and Android back returns to the chat',
      'Build details are one tap away instead of filling the screen',
    ],
  ),
  (
    version: '1.0.0',
    date: 'September 2026',
    changes: [
      'Verify a finished build with real pings and see pass/fail evidence',
      'Dry-run a plan first: what gets built, before anything is typed',
      'Open and audit any saved .pkt - even grade it against a target plan',
      'Topology preview: see the network drawn before you build it',
      'New coverage: ASA policy + NAT, IPv6 dual-stack, wireless SSIDs, '
          'voice (CME), RADIUS EAP',
      'Build history dashboard and secrets stored in the OS keychain',
    ],
  ),
];

/// The first-run tour: a short, dismissible walkthrough of what the app can
/// do, shown once.  Every panel ends in an action, not just text.
class FirstRunTour extends StatelessWidget {
  final SettingsService settings;
  final VoidCallback? onDone;

  /// Called only when the user reaches the end. Skipping is an exit, not a
  /// commitment, so it must not trigger whatever this starts.
  final VoidCallback? onFinish;

  const FirstRunTour({
    super.key,
    required this.settings,
    this.onDone,
    this.onFinish,
  });

  Future<void> show(BuildContext context) async {
    if (settings.tourDone) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => this,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = <({String title, String body, IconData icon})>[
      (
        title: 'Describe it. It builds it.',
        body:
            'Type a network in plain English - "2 routers, a switch, 3 PCs, '
            'DHCP and AAA on a server, firewalls, IPv6" - and the app plans '
            'it, validates it, and builds it in Packet Tracer.',
        icon: Icons.chat_bubble_outline,
      ),
      (
        title: 'Preview before you commit',
        body:
            'Dry-run the plan to see exactly what would be placed, cabled, '
            'typed and configured - with warnings for anything that looks '
            'wrong. The topology preview draws it first.',
        icon: Icons.slow_motion_video,
      ),
      (
        title: 'Proof it works',
        body:
            'After a build, Verify runs real pings across the network and '
            'shows pass/fail evidence per test. Open any saved .pkt to '
            'audit, diff or grade it.',
        icon: Icons.verified_outlined,
      ),
      (
        title: 'Practice with Packet Tracer labs',
        body:
            'Open Practice Labs to build a topology, repair a broken file, '
            'or take a timed CCNA or ENCOR practice exam. Save both revisions '
            'of a repair to review the evidence later.',
        icon: Icons.school_outlined,
      ),
      (
        title: 'Everything is a button',
        body:
            'Every feature in the app - planning, tools, audits, corrections '
            '- is in the Action Hub, searchable from the chat box. Nothing '
            'is hidden behind a menu you have to know about.',
        icon: Icons.grid_view_outlined,
      ),
    ];

    return Dialog(
      child: DefaultTabController(
        length: pages.length,
        child: SizedBox(
          width: 420,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TabPageSelector(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  selectedColor: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 12),
                // Fixed height, scrollable pages: long copy must never
                // overflow the dialog on a small window.
                SizedBox(
                  height: 200,
                  child: TabBarView(
                    children: [
                      for (final p in pages)
                        SingleChildScrollView(
                          child: Column(
                            children: [
                              Icon(
                                p.icon,
                                size: 44,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(height: 14),
                              Text(
                                p.title,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                p.body,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                // A Builder so the button context sits BELOW the
                // DefaultTabController it reads - the widget's own context is
                // above it, which throws.
                Builder(
                  builder: (buttonContext) {
                    final controller = DefaultTabController.of(buttonContext);
                    // AnimatedBuilder so the last page's button can say what
                    // it actually does instead of a permanent 'Next'.
                    return AnimatedBuilder(
                      animation: controller,
                      builder: (context, _) => Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () async {
                              await settings.markTourDone();
                              if (buttonContext.mounted) {
                                Navigator.of(buttonContext).pop();
                              }
                              onDone?.call();
                            },
                            child: const Text('Skip'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: () async {
                              if (controller.index < pages.length - 1) {
                                // Someone who asked the system not to animate
                                // gets the same next page, without the slide.
                                if (MediaQuery.disableAnimationsOf(
                                  buttonContext,
                                )) {
                                  controller.animateTo(
                                    controller.index + 1,
                                    duration: Duration.zero,
                                  );
                                } else {
                                  controller.animateTo(controller.index + 1);
                                }
                                return;
                              }
                              await settings.markTourDone();
                              if (buttonContext.mounted) {
                                Navigator.of(buttonContext).pop();
                              }
                              onFinish?.call();
                            },
                            child: Text(
                              controller.index < pages.length - 1
                                  ? 'Next'
                                  : 'Show me around',
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A compact "what's new" card shown (once per version) at the top of the
/// Action Hub so existing users see what changed without a full tour.
///
/// The hub's list is lazy: the card is its first row, so a release with a
/// long list pushed the first feature group off the panel and the hub
/// opened on release notes instead of on the product. Three bullets is the
/// most the card may take; the rest is a line pointing at Settings.
class ChangelogCard extends StatelessWidget {
  static const int _bullets = 3;

  final SettingsService settings;

  const ChangelogCard({super.key, required this.settings});

  @override
  Widget build(BuildContext context) {
    // Rebuild on dismiss: the card must vanish the moment it is dismissed,
    // not the next time the hub is opened.
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => _card(context),
    );
  }

  Widget _card(BuildContext context) {
    if (kChangelogEntries.isEmpty) return const SizedBox.shrink();
    final latest = kChangelogEntries.first;
    if (settings.seenChangelog == latest.version) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.auto_awesome,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'New in ${latest.version} (${latest.date})',
                  style: theme.textTheme.titleSmall,
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Dismiss',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => settings.markChangelogSeen(latest.version),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (final change in latest.changes.take(_bullets))
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('  •  ', style: theme.textTheme.bodySmall),
                    Expanded(
                      child: Text(change, style: theme.textTheme.bodySmall),
                    ),
                  ],
                ),
              ),
            if (latest.changes.length > _bullets)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'and ${latest.changes.length - _bullets} more in Settings',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
