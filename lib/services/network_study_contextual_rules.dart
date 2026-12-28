/// Each group is required; phrases within a group are alternatives. The
/// first group also indexes candidates to avoid scanning every lesson.
const contextualOperationalRules = <(String, List<List<String>>)>[
  (
    'fund-dhcp-offer-not-lease',
    [
      ['offer'],
      ['169 254', 'request or ack', 'does offer'],
      ['client', 'capture', 'lease'],
    ],
  ),
  (
    'context-positive-cache-before-migration',
    [
      ['authoritative'],
      ['resolver'],
      ['old one', 'new address', 'old address', 'old ip'],
      ['portal', 'moved', 'migration', 'record', 'still'],
    ],
  ),
  (
    'op-edge-tcp-refused-vs-timeout',
    [
      ['connection refused'],
      ['https', 'tcp'],
      ['firewall', 'api', 'listener'],
    ],
  ),
  (
    'design:dns-nxdomain-nodata',
    [
      ['noerror'],
      ['ns', 'authority'],
      ['referral', 'nxdomain', 'no a answer'],
    ],
  ),
  (
    'context-gateway-icmp-is-not-app-proof',
    [
      ['ping', 'icmp'],
      ['https', 'dns', 'tcp sessions', 'snmp', 'nat'],
      ['proves', 'prove', 'بيأكد', 'دليل', 'سمح'],
      [
        'application',
        'session',
        'gateway',
        'local',
        'service',
        'نفسه',
        'السيرفر',
      ],
    ],
  ),
  (
    'context-gateway-icmp-is-not-app-proof',
    [
      ['iperf', 'lan test'],
      ['local', 'lan'],
      ['internet', 'nat'],
      ['prove', 'healthy'],
    ],
  ),
  (
    'context-route-table-vs-forwarding-evidence',
    [
      ['جدول التوجيه', 'بجدول التوجيه', 'rib', 'routing table'],
      ['للتمرير', 'fib', 'forwarding table'],
      ['الفرق', 'difference', 'intermittent', 'متقطع'],
    ],
  ),
  (
    'campus-power-budget-room',
    [
      ['poe'],
      ['budget', 'watts'],
      ['reboot', 'green link', 'aps reboot'],
    ],
  ),
  (
    'design:field-m-reset',
    [
      ['counter', 'counters'],
      ['negative packets', 'counter fell', 'after a restart'],
    ],
  ),
  (
    'context-artifact-proof-version-boundary',
    [
      ['same filename', 'filename', 'screenshot', 'صورة'],
      ['old file', 'revisions', 'revision', 'تثبت', 'مخطط'],
      ['ping', 'same network', 'vlan', 'observations', 'lab file'],
    ],
  ),
  (
    'context-service-recovery-timeline',
    [
      ['timestamps', 'link up', 'link down'],
      ['service outage', 'traffic actually recovered', 'application recovered'],
      ['report', 'evidence', 'longer'],
    ],
  ),
  (
    'context-failover-new-not-old-session',
    [
      ['باك اب', 'احتياطي', 'التحويل'],
      ['مكالمات', 'المكالمات'],
      ['قديمة', 'جديدة', 'القديمة', 'الجديدة'],
    ],
  ),
  (
    'observability-gui-affordance-disabled',
    [
      ['simulator', 'model'],
      ['counter', 'counters'],
      ['absence', 'panel', 'never shows'],
    ],
  ),
  (
    'context-link-up-isnt-vlan-forwarding',
    [
      ['vlan', 'port', 'link', 'منفذ'],
      [
        'old lease',
        'green jacks',
        'vlan exists',
        'vlan 40',
        'allowed vlans',
        'up on the spreadsheet',
        'link up',
        'uplink light',
        'طابعة',
        'مقبس',
      ],
      [
        'jack',
        'trunk',
        'switch',
        'lease',
        'mac',
        'port',
        'uplink',
        'منفذ',
        'مقبس',
      ],
    ],
  ),
  (
    'context-stp-stable-blocking',
    [
      ['spanning tree', 'stp'],
      ['blocked', 'blocking'],
      ['port', 'uplink', 'loop', 'broken'],
    ],
  ),
  (
    'switch-crc-unidirectional',
    [
      ['crc', 'crcs'],
      ['receiver', 'receiving', 'other side', 'one side', 'direction'],
      ['replace', 'gains', 'increasing', 'rising', 'fault'],
    ],
  ),
  (
    'ops-crc-rate',
    [
      ['crc'],
      ['نقل ملف', 'file transfer', 'while transferring'],
      ['counter', 'عداد', 'fault', 'بدل', 'السلك'],
    ],
  ),
  (
    'switch-vlan-lockout',
    [
      ['management vlan'],
      ['allowed list', 'after a trunk edit', 'both ends'],
    ],
  ),
  (
    'managed-endpoint-lease-identifier',
    [
      ['dhcp'],
      ['dock', 'usb c', 'الدّوك', 'الدوك', 'بطاقة', 'interface'],
      ['reservation', 'identity', 'name', 'حجوزات', 'اسم'],
    ],
  ),
  (
    'context-lease-policy-after-edit',
    [
      ['dhcp', 'lease', 'leases'],
      [
        'old mask',
        'old address',
        'old option',
        'received the new option',
        'new option',
      ],
      ['server', 'changed', 'update', 'change', 'fresh'],
    ],
  ),
  (
    'op-edge-dhcp-unicast-renew-option82',
    [
      ['option 82'],
      ['unicast', 'renewal', 'renew'],
      ['decisive', 'lease', 'absence', 'later'],
    ],
  ),
  (
    'fund-dhcp-offer-not-lease',
    [
      ['dhcp'],
      ['offer'],
      ['request', 'ack', 'lease', '169 254', 'gateway'],
    ],
  ),
  (
    'op-edge-dhcp-inform-with-static-ip',
    [
      ['dhcpinform'],
      ['static', 'statically', 'options', 'replace'],
    ],
  ),
  (
    'op-edge-dhcp-relay-link-selection',
    [
      ['giaddr'],
      ['relay'],
      ['pool', 'allocation', 'select'],
    ],
  ),
  (
    'context-servfail-not-nxdomain',
    [
      ['servfail'],
      ['resolver', 'dns', 'name', 'اسم', 'موزع'],
      ['exist', 'nxdomain', 'absence', 'prove', 'محذوف', 'انحذف'],
    ],
  ),
  (
    'op-edge-ftp-passive-client-data',
    [
      ['ftp'],
      ['pasv', 'passive'],
      ['listing', 'login', 'connection'],
    ],
  ),
  (
    'op-edge-dns-srv-alias-target',
    [
      ['srv'],
      ['cname'],
      ['target', 'valid', 'alias'],
    ],
  ),
  (
    'svc-dns-views',
    [
      ['internal name', 'dns view', 'different dns view'],
      ['resolver', 'resolution', 'lookup', 'looked up'],
    ],
  ),
  (
    'op-edge-firewall-icmp-vs-web-policy',
    [
      ['ping'],
      ['https'],
      ['certificate', 'الشهادة', 'tls handshake'],
    ],
  ),
  (
    'rf-ssid',
    [
      ['ssid'],
      ['successful roam', 'roaming', 'roam'],
      ['bars', 'farther', 'which ap', 'client'],
    ],
  ),
  (
    'campus-neighbor-list-evidence',
    [
      ['802 11k', 'neighbor report'],
      ['farther', 'guarantee', 'select', 'support'],
    ],
  ),
  (
    'begin-multi-floor-access-point-placement',
    [
      ['mesh'],
      ['backhaul', 'weak uplink', 'root'],
      ['slow', 'signal', 'phone', 'الانترنت', 'اختبر'],
    ],
  ),
  (
    'rf-width',
    [
      ['80 mhz'],
      ['at noon', 'worse', 'wider channel'],
      ['classrooms', 'throughput', 'measure', 'roll'],
    ],
  ),
  (
    'rf-rssi-snr',
    [
      ['اشارة', 'الاشارة', 'إشارة', 'signal'],
      ['ازدحام', 'مزدحمة', 'قناة مزدحمة', 'strong signal'],
      ['الفرق', 'قوية', 'ضعيف', 'interference'],
    ],
  ),
  (
    'design:prefix-specificity',
    [
      ['administrative distance'],
      ['static', 'ospf'],
      ['which', 'what', 'first', 'match'],
    ],
  ),
  (
    'context-ospf-adjacent-not-forwarding',
    [
      ['ospf'],
      ['full', 'adjacency'],
      ['subnet', 'prefix', 'route'],
      ['cannot', 'still', 'newly', 'after'],
    ],
  ),
  (
    'validation-hop-silence',
    [
      ['hop', 'hops'],
      ['silent', 'stars', 'star', 'timeout'],
      ['trace', 'destination', 'firewall'],
    ],
  ),
  (
    'design:icmp-source-selection',
    [
      ['مصدر', 'المصدر', 'source'],
      ['ping'],
      ['راوتر', 'راوترات', 'router'],
      ['VLAN', 'كمبيوترات', 'clients', 'رجوع'],
    ],
  ),
  (
    'datacenter-ecmp-single',
    [
      ['ecmp', 'equal next hops'],
      ['single', 'download', 'flow'],
      ['bytes', 'split', 'hash', 'expected'],
    ],
  ),
  (
    'fund-dhcpv6-gateway',
    [
      ['dhcpv6'],
      ['default route', 'router advertisement'],
      ['lease', 'global', 'installed', 'supply'],
    ],
  ),
  (
    'ipv6x-deprecate-preferred',
    [
      ['preferred lifetime'],
      ['valid lifetime'],
      ['connections', 'renumber', 'address'],
    ],
  ),
  (
    'op-edge-ipv6-rio-no-default',
    [
      ['router lifetime'],
      ['specific reachability', 'specific route', 'nonzero', 'rio'],
      ['zero', 'default'],
    ],
  ),
  (
    'fund-ra-router-lifetime',
    [
      ['slaac'],
      ['default router'],
      ['لحظة', 'صفر', 'zero', 'lifetime'],
      ['عنوان', 'remove', 'prefix'],
    ],
  ),
  (
    'fund-v6-dad',
    [
      ['tentative'],
      ['duplicate', 'dad', 'cloned'],
      ['proof', 'pass', 'does', 'until'],
    ],
  ),
  (
    'fund-prefix-delegation',
    [
      ['delegated', 'ia_pd'],
      ['wan', 'downstream', 'prefix'],
      ['link local', 'link-local', 'host address'],
    ],
  ),
  (
    'op-edge-ipv6-next-hop-interface-scope',
    [
      ['fe80'],
      ['different ports', 'different interfaces', 'مختلفتين', 'two neighbors'],
      ['duplicate', 'scope', 'واجهة'],
    ],
  ),
  (
    'op-edge-ipv6-atomic-fragment-isolation',
    [
      ['fragment header'],
      ['offset zero', 'offset 0'],
      ['cleared', 'more flag', 'more fragments'],
    ],
  ),
  (
    'fund-pmtu-ipv6',
    [
      ['ipv6'],
      ['tunnel'],
      ['mtu', 'small requests', 'larger responses', 'hang'],
    ],
  ),
  (
    'transport-zero-probe',
    [
      ['zero window', 'zero-window'],
      ['disk', 'probes', 'receiver', 'link speed', 'المستقبل', 'سرعة'],
    ],
  ),
  (
    'transport-sack-example',
    [
      ['sack'],
      ['ack'],
      ['1000', '1500', 'block'],
    ],
  ),
  (
    'context-mirror-offload-vs-wire-data',
    [
      ['mirror', 'mirrored', 'offload'],
      ['checksum', 'checksums', 'retransmission', 'duplicates'],
      ['capture', 'trace', 'wire'],
    ],
  ),
  (
    'context-tunnel-udp-is-not-tcp-mss',
    [
      ['udp'],
      ['tunnel', 'vpn', 'large datagrams'],
      ['tcp mss', 'mss fix', 'mss'],
    ],
  ),
  (
    'switch-monitor-counters-reset',
    [
      ['counter', 'counters'],
      [
        'same after',
        'active cable fault',
        'after a restart',
        'negative packets',
      ],
      ['crc', 'restart', 'chart', 'historical', 'negative'],
    ],
  ),
  (
    'op-edge-snmp-poll-vs-trap',
    [
      ['polls', 'polling', 'monitoring polls'],
      ['traps', 'trap'],
      ['respond', 'direction', 'manager'],
    ],
  ),
  (
    'op-edge-bfd-echo-vs-async-control',
    [
      ['bfd'],
      ['echo'],
      ['control', 'healthy', 'session'],
    ],
  ),
  (
    'op-edge-time-ntp-reach-mask-octal',
    [
      ['ntp'],
      ['377', 'octal'],
      ['offset', 'peer', 'selected', 'synchron'],
    ],
  ),
  (
    'context-artifact-proof-version-boundary',
    [
      [
        'same filename',
        'saved coordinates',
        'offline export',
        'screenshot',
        'صورة',
      ],
      ['revision', 'offline', 'live ping', 'cable bend', 'مخطط', 'مطبق'],
      ['saved', 'old file', 'file', 'test', 'vlan', 'release notes'],
    ],
  ),
  (
    'context-failover-new-not-old-session',
    [
      ['failover', 'backup', 'isp احتياطي', 'تحويل'],
      ['session', 'old calls', 'sip', 'tcp sessions', 'مكالمات'],
      [
        'new calls',
        'new traffic',
        'new connections',
        'state',
        'قديمة',
        'جديدة',
        'nat',
      ],
    ],
  ),
  (
    'industrial-dual-ups-cabinet',
    [
      ['ups', 'power strip'],
      ['shared', 'single', 'both'],
      ['switches', 'firewall', 'failure', 'redundan'],
    ],
  ),
  (
    'op-edge-dhcp-pool-explicit-static-spacing',
    [
      ['dhcp'],
      [
        'single start',
        'partially full ranges',
        'static in middle',
        'طابعة ثابتة',
        'ثابتة بالنص',
      ],
      ['reserve', 'range', 'مجال', 'استثنيها'],
    ],
  ),
  (
    'design:field-e-minlinks',
    [
      ['lag', 'lacp', 'second physical cable'],
      ['member', 'uplink'],
      ['capacity', 'twice', 'idle'],
    ],
  ),
  (
    'context-dns-address-not-service-health',
    [
      ['dns', 'يحل', 'بيطلع'],
      [
        'two ips',
        'two addresses',
        'each address',
        'both addresses',
        'round robin',
        'عنوانين',
        'عنوانين',
      ],
      ['health', 'listener', 'service running', 'backend', 'الخدمة', 'السيرفر'],
      [
        'lookup',
        'resolve',
        'resolves',
        'returns',
        'record',
        'يرجع',
        'بيعطيني',
        'عناوين',
      ],
    ],
  ),
  (
    'context-wireless-vertical-contention',
    [
      ['floors', 'upstairs', 'downstairs', 'الطوابق', 'طابقين', 'فوق', 'تحت'],
      [
        'same channel',
        'copied channel',
        'channel reuse',
        'نفس القناة',
        'القناة نفسها',
      ],
      [
        'overlap',
        'collide',
        'heatmap',
        'capacity',
        'slow',
        'retries',
        'التداخل',
        'السعة',
        'التغطية',
        'بطيء',
      ],
    ],
  ),
  (
    'design-ha-shared-ups',
    [
      ['ups', 'بطارية'],
      [
        'same ups',
        'share the same',
        'shared',
        'both plug into',
        'نفس البطارية',
        'نفس ups',
        'مشتركة',
      ],
      ['switch', 'switches', 'uplink', 'rack', 'سويتش', 'سويتشين', 'سويتشات'],
      [
        'failure',
        'independent',
        'redundant',
        'lose both',
        'يطفوا',
        'مستقل',
        'عطل',
        'احتياط',
      ],
    ],
  ),
  (
    'context-dns-change-existing-session',
    [
      ['dns'],
      [
        'existing tcp session',
        'existing connection',
        'old connection',
        'اتصال مفتوح',
        'الاتصال القديم',
      ],
      [
        'new address',
        'fresh tab',
        'old address',
        'connects elsewhere',
        'عنوان تاني',
        'عنوان جديد',
      ],
      [
        'dns change',
        'changed dns',
        'updated the record',
        'changed the a record',
        'تغيير dns',
        'غيرنا dns',
        'غيرت dns',
      ],
    ],
  ),
  (
    'context-aligned-reserved-subnet-blocks',
    [
      ['dhcp', 'subnet', 'subnets', 'كتل', 'العناوين'],
      ['reserved', 'reserves', 'reservation', 'محجوز', 'محجوزة'],
      [
        'partially full ranges',
        'single start count',
        'separated',
        'contiguous',
        'aligned',
        'فجوتين',
        'كتلتين',
      ],
    ],
  ),
  (
    'context-dual-stack-independent-defaults',
    [
      ['ipv4'],
      ['ipv6 default route', 'ipv6 gateway', 'مسار ipv6', 'بوابة ipv6'],
      ['lease', 'dhcp', 'الايجار', 'ايجار'],
      [
        'remove',
        'removing',
        'expired',
        'expires',
        'losing',
        'lost',
        'انتهي',
        'انتهى',
        'راح',
      ],
    ],
  ),
];
