// Universal intent model: target-agnostic network description.
// Adapters compile this into GNS3 / Cisco / PT / Terraform.
import '../services/pkt/pkt_config_preservation.dart';
import '../services/nlu/lexicon.dart';
import '../services/nlu/parser.dart' as brief_reader;
import '../services/human_language.dart';
import 'normalized_message.dart';
import 'typed_plan_config.dart';
import 'dart:convert';
import 'dart:ui' show Offset;

import '../services/nlu/slots.dart';
import '../services/nlu/routing_constraints.dart';
import '../services/nlu/requirement_scope_reader.dart';
import '../services/networking_help_reader.dart';
import '../services/packet_tracer/catalog.dart';
import '../services/packet_tracer/brief_reader.dart' show PtBriefRequest;
import '../services/packet_tracer/endpoint_reference.dart';
import '../services/sizing_service.dart';
import '../services/plan_working_data_budget.dart';
import '../services/net_design_knowledge.dart';

// The intent model is one library split across part files by seam:
// the building-block types, the device-kind table, the security
// intent, and the advice reader live beside this file; the plan class
// itself ([NetworkIntent]) stays here because a class cannot be split.
part 'network_intent_nodes.dart';
part 'network_intent_kinds.dart';
part 'network_intent_security.dart';
part 'network_intent_advice.dart';

class NetworkIntent {
  // Hoisted hot-path patterns (perf): constructed once instead of per call.
  static final RegExp _rx1 = RegExp(r'[^a-z0-9]');
  static final RegExp _rx2 = RegExp(r'-(\d{1,3})\s*$');
  static final RegExp _rx3 = RegExp(
    r'\b\d+\s*(?:routers?|switches|switch|pcs?|servers?|laptops?|'
    r'printers?|firewalls?|phones?|tablets?|clouds?|modems?)\b|'
    r'\b\d+\s+wired\s+(?:pcs?|computers?|workstations?|desktops?|printers?)\b',
  );
  static final RegExp _rx4 = RegExp(
    r'\b(username|user|login|account|name|cli(?:ent)?\s?name|clinet\s?name)\b\s*'
    r'((?:is|:|=)\s*)?([A-Za-z0-9_.-]+)'
    r'[\s\S]{0,80}?(?:password|pass|pwd|passwd|secret)\s*(?:is\s+|[:=]\s*)?([^\s,.;]+)',
    caseSensitive: false,
  );
  static final RegExp _rx5 = RegExp(r'[\u0600-\u06ff]');
  static final RegExp _rx6 = RegExp(
    r'\bftp\s+(?:user|username)\s+([A-Za-z0-9_.-]+)[^\n.]{0,80}?(?:password|pass)\s+([^\s,.]+)',
    caseSensitive: false,
  );
  static final RegExp _rx7 = RegExp(
    r'\bemail\s+domain\s+([a-z0-9][a-z0-9.-]+)',
    caseSensitive: false,
  );
  static final RegExp _rx8 = RegExp(r'[.,;]+$');
  static final RegExp _rx9 = RegExp(
    r'(?:pre[- ]?shared|preshared|psk)\s*(?:key)?\s*(?:is|:|=)?\s*([^\s,.]+)',
    caseSensitive: false,
  );
  static final RegExp _rx10 = RegExp(
    r'\bkey\s*(?:is|:|=)\s*([^\s,.]+)',
    caseSensitive: false,
  );
  static final RegExp _rx11 = RegExp(
    r'enable\s+secret\s+([^\s,;.]+)',
    caseSensitive: false,
  );
  static final RegExp _rx12 = RegExp(
    r'\b(use|switch to|change to|change it to|change\s+(?:the\s+)?routing(?:\s+protocol)?\s+to|set\s+(?:the\s+)?routing(?:\s+protocol)?\s+to|set|go with|prefer|instead of|'
    r'rather than|make it)\b',
  );
  static final RegExp _rx13 = RegExp(r'`[^`\n]*`|"[^"\n]*"|\x27[^\x27\n]*\x27');
  static final RegExp _rx14 = RegExp(
    r'\b(?:ssid|password|secret|psk)\s+(?:name\s+)?[^\s,;]+',
    caseSensitive: false,
  );
  static final RegExp _rx15 = RegExp(
    r"\b(?:do\s+not|don['’]?t|never|must\s+not|should\s+not|"
    r'not|no|without|avoid|instead\s+of|rather\s+than)\b',
  );
  static final RegExp _rx16 = RegExp(r'\b(?:needed|required|wanted)\b');
  static final RegExp _rx17 = RegExp(
    r'\b(?:use|using|run|running|configure|enable|add|put|set|change|'
    r'keep|preserve)\b',
  );
  static final RegExp _rx18 = RegExp(r'\b(?:but|however)\b');
  static final RegExp _rx19 = RegExp(
    r'\b(?:not|no|never|without|instead\s+of)\b[^.;]{0,20}$',
  );
  static final RegExp _rx20 = RegExp(
    r'\b(?:full\s+mesh|mesh\s+(?:topology|network)|meshed|mesh)\b',
  );
  static final RegExp _rx21 = RegExp(
    r'\b(?:ring\s+(?:topology|network)|(?:a|one|single)\s+ring|'
    r'token\s+ring|in\s+a\s+ring|circular\s+(?:topology|network))\b',
  );
  static final RegExp _rx22 = RegExp(r'\bbus\s+(?:topology|network)\b');
  static final RegExp _rx23 = RegExp(r'\bdaisy[-\s]?chain(?:ed|ing)?\b');
  static final RegExp _rx24 = RegExp(r'^([a-z]+)(.*)$');
  static final RegExp _rx25 = RegExp(
    r'\b(fa|gi|eth|te|se|s|g)\s*\d+(?:[/.]\d+)*',
    caseSensitive: false,
  );
  static final RegExp _rx26 = RegExp(r'[.;\n]');
  static final RegExp _rx27 = RegExp(r',|\band\b');
  static final RegExp _rx28 = RegExp(r'\bno\s+shutdown\b');
  static final RegExp _rx29 = RegExp(r'\bshutdown\b');
  static final RegExp _rx30 = RegExp(
    // "Fa0/3 is in vlan 20", "Fa0/3 in vlan 20", "Fa0/3 access vlan 20"
    r'^\s*(?:is\s+)?(?:in|into|to|on|access\s+vlan)\s+(?:vlan\s+)?(\d{1,4})\b',
  );
  static final RegExp _rx31 = RegExp(r'\baccess\s+vlan\s+(\d{1,4})\b');
  static final RegExp _rx32 = RegExp(
    r'\bvlan\s+(\d{1,4})\s+(?:on|in|to|for)\b',
  );
  static final RegExp _rx33 = RegExp(r'\bnative\s+vlan\s+(\d{1,4})\b');
  static final RegExp _rx34 = RegExp(r'\btrunk\b');
  static final RegExp _rx35 = RegExp(
    r'trunk[^.;]{0,40}?allowing\s+(?:vlans?\s*)?'
    // A following "<n> <device kind>" is the global inventory
    // resuming ("...vlans 10 and 20, 1 router..."), not
    // another allowed VLAN.
    r'(\d{1,4}(?:\s*(?:,|and)\s*\d{1,4}(?!\s+(?:routers?|switch(?:es)?|pcs?|servers?)\b))*)',
  );
  static final RegExp _rx36 = RegExp(r'\d{1,4}');
  static final RegExp _rx37 = RegExp(r'ospf[^\n;]{0,60}?area\s+(\d{1,5})');
  static final RegExp _rx38 = RegExp(
    r'router\s+ospf\s+(\d{1,5})|ospf\s+process\s+(\d{1,5})',
  );
  static final RegExp _rx39 = RegExp(r'eigrp\s+(?:as\s+)?(\d{1,5})');
  static final RegExp _rx40 = RegExp(r'bgp\s+(?:as\s+)?(\d{2,5})');
  static final RegExp _rx41 = RegExp(
    r'static\s+route\s+(?:to\s+)?(\d{1,3}(?:\.\d{1,3}){3})\s*(?:/\s*(\d{1,2}))?'
    r'\s+(?:via|through)\s+(\d{1,3}(?:\.\d{1,3}){3})',
  );
  static final RegExp _rx42 = RegExp(
    r'\b(?:default\s+route|route\s+of\s+last\s+resort)\b'
    r'(?:\s+(?:via|through|to))?\s*(\d{1,3}(?:\.\d{1,3}){3})',
  );
  static final RegExp _rx43 = RegExp(
    r'\bip\s+route\s+(\d{1,3}(?:\.\d{1,3}){3})\s+'
    r'(\d{1,3}(?:\.\d{1,3}){3})\s+(\d{1,3}(?:\.\d{1,3}){3})',
  );
  static final RegExp _rx44 = RegExp(
    // Dots allowed in the window: the address itself contains them.
    r'\bstatic\s+nat\b[^;\n]{0,90}?(\d{1,3}(?:\.\d{1,3}){3})',
  );
  static final RegExp _rx45 = RegExp(r'\d{1,3}(?:\.\d{1,3}){3}');
  static final RegExp _rx46 = RegExp(
    r'\bnat\s+pool\b[^;\n]{0,60}?(\d{1,3}(?:\.\d{1,3}){3})'
    r'\s*(?:to|through|-)\s*(\d{1,3}(?:\.\d{1,3}){3})',
  );
  static final RegExp _rx47 = RegExp(
    r'\bno\s+(?:pat|nat)\b|\bwithout\s+(?:pat|nat)\b|'
    r'\bdisable\s+nat\b|\bnat\s+(?:is\s+)?disabled\b',
    caseSensitive: false,
  );
  static final RegExp _rx48 = RegExp(r'[,;.\n!?]');
  static final RegExp _rx49 = RegExp(
    r'^\s+(?:(?:is|are|was|were|be)\s+)?(?:not|never|no\s+longer)\s+'
    r'(?:needed|required|wanted|used|enabled|desired)\b',
  );
  static final RegExp _rx50 = RegExp(r'^\s*connect\b', caseSensitive: false);
  static final RegExp _rx51 = RegExp(
    r'\b(?:add|remove|delete|create|replace|rename|configure|assign)\b',
    caseSensitive: false,
  );
  static final RegExp _rx52 = RegExp(
    r'(?:,|\band\b)\s*(?=(?:add|include|also\s+add)\b)',
    caseSensitive: false,
  );
  static final RegExp _rx53 = RegExp(
    r'\bno\s+(?:ospf|eigrp|rip|bgp|dynamic\s+rout(?:e|ing))\b',
  );
  static final RegExp _rx54 = RegExp(r'[,.;]');
  static final RegExp _rx55 = RegExp(
    r'\b(?:make|change|changing|update|updating|set|setting|turn|'
    r'give\s+it|edit|editing|modify|modifying|adjust|adjusting)\b',
  );
  static final RegExp _rx56 = RegExp(r'\b(?:instead|total|exactly)\b');
  static final RegExp _rx57 = RegExp(r'[^a-z0-9]+');
  static final RegExp _rx58 = RegExp(r'\s+');
  static final RegExp _rx59 = RegExp(r'^\d');
  static final RegExp _rx60 = RegExp(
    r'\b(?:dhcp|dns|https?|web|aaa|radius|tacacs|ftp|mail|email|ntp|syslog)\b',
  );
  static final RegExp _rx61 = RegExp(
    r'(\d{1,4})\s*(?:pcs?|routers?|switch(?:es)?|servers?|laptops?|'
    r'printers?)\s+(?:at|in|for)\s+\w+',
  );
  static final RegExp _rx62 = RegExp(
    r'\b(?:dhcp|dns|https?|web|aaa|radius|tacacs|ftp|mail|email|ntp|syslog|'
    r'ospf|eigrp|bgp|rip|vlans?|vpn|ipsec|hsrp|lacp|etherchannel|acls?|nat|pat|'
    r'password|passwd|username|secret)\b',
    caseSensitive: false,
  );
  static final RegExp _rx63 = RegExp(r'[\s,.;:]+$');
  static final RegExp _rx64 = RegExp(r'\b(?:more\s+than|over)\b');
  static final RegExp _rx65 = RegExp(
    r'^(?:ok|okay|yes|yeah|sure|alright|go\s+ahead|do\s+it)\b[^.]{0,30}'
    r'\b(?:build|make|run|start|do|compile|go)\b',
  );
  static final RegExp _rx66 = RegExp(
    r'\b(?:and|,)\s*\d{1,4}\s*(?:pcs?|computers?|routers?|switch(?:es)?'
    r'|servers?|laptops?|printers?|firewalls?|phones?)\b',
  );
  static final RegExp _rx67 = RegExp(
    r'(\d+)\s*(pcs?|routers?|switch(?:es)?|servers?)\s+(?:at|in|for)\s+(hq|headquarters)\b',
  );
  static final RegExp _rx68 = RegExp(r'(?<=[.;])\s+');
  static final RegExp _rx69 = RegExp(
    r'\b(?:hq|headquarters)\b',
    caseSensitive: false,
  );
  static final RegExp _rx70 = RegExp(r'^([a-z]+?)(\d{1,3})$');
  static final RegExp _rx71 = RegExp(r'[\s,;&|-]+');
  static final RegExp _rx72 = RegExp(
    r'\b([a-z0-9]+)\s+([sfg])\s+(\d+)\/(\d+)\s*'
    r'(?:-|–|to|through|thru)\s*(\d+)(?:\/(\d+))?',
    caseSensitive: false,
  );
  static final RegExp _rx73 = RegExp(r'''[.,;:)\]}"']+$''');
  static final RegExp _rx74 = RegExp(r'[A-Za-z0-9\u0600-\u06ff]');
  static final RegExp _rx75 = RegExp(r'[.,;)\]}]+$');
  static final RegExp _rx76 = RegExp(
    r'(\d{1,2}(?::\d{2})?\s*(?:am|pm)?)\s*'
    r'(?:to|-|until|through|till|الى|الي|حتي)\s*'
    r'(\d{1,2}(?::\d{2})?\s*(?:am|pm)?)',
    caseSensitive: false,
  );
  static final RegExp _rx77 = RegExp(r'[0-9]');
  static final RegExp _rx78 = RegExp(r'[^\r\n]+');
  static final RegExp _rx79 = RegExp(
    r'^\s*(?:no[ \t]+)?(?:service[ \t]+password-encryption|'
    r'crypto[ \t]+key[ \t]+(?:generate|zeroize)\b)',
    caseSensitive: false,
  );
  static final RegExp _rx80 = RegExp(r'''^["']|["']$''');
  static final RegExp _rx81 = RegExp(r'[.,;:]+$');
  static final RegExp _rx82 = RegExp(r'[.,;:)]+$');
  static final RegExp _rx83 = RegExp(r'[^a-z0-9+#-]+');
  static final RegExp _rx84 = RegExp(
    r'\b(?:users?|staff|employees|workstations)\b',
  );
  static final RegExp _rx85 = RegExp(
    r'\b([\w-]+(?:\s+[\w-]+){0,3}?)\s+in\s+vlan\s*(\d{1,4})\b',
  );
  static final RegExp _rx86 = RegExp(
    r'\bvlan\s*(\d{1,4})\s+for\s+([^,.;:!?\r\n]*?)'
    r'(?=\s*(?:(?:and\s+)?vlan\s*\d|[,.;:!?\r\n]|$))',
  );
  static final RegExp _rx87 = RegExp(
    r'\b(\d{1,4})\s*(?:users?|employees?|people|staff|students?|seats?|'
    r'desks?|heads?)\b',
    caseSensitive: false,
  );
  static final RegExp _rx88 = RegExp(
    r'^(?:on|is|runs?|=|:|at|for|via|to|served by)?$',
  );
  static final RegExp _rx89 = RegExp(r'\d{1,3}(?:\.\d{1,3}){3}');
  static final RegExp _rx90 = RegExp(r'(\d+\.\d+\.\d+\.\d+)\s*/\s*(\d+)');
  static final RegExp _rx91 = RegExp(r'(?:route\s+to|via|through)\s*$');
  static final RegExp _rx92 = RegExp(
    r'(serial|\bwan\b|leased[- ]line|back[- ]to[- ]back|frame relay|dsl)',
  );
  static final RegExp _rx93 = RegExp(
    r'(\w+)\s*([sfg])\s*(\d+(?:/\d+){0,2})\s*(?:connects?\s*to|to)\s*(\w+)\s*([sfg])\s*(\d+(?:/\d+){0,2})',
  );
  static final RegExp _rx94 = RegExp(
    r'(\w+)\s+and\s+(\w+)\s+connect[^.]*?\b([sfg])\s*(\d+(?:/\d+){0,2})\s+on\s+both',
  );
  static final RegExp _rx95 = RegExp(
    r'\bconnects?\s+(?:the\s+)?routers?\s+to\s+each\s+other[^.]*?\b([sfg])\s*(\d+(?:/\d+){0,2})\s+on\s+both(?:\s+sides)?\b',
  );
  static final RegExp _rx96 = RegExp(
    r'(\w+)\s+connects?\s*to\s+(\w+)\s*([sfg])\s*(\d+(?:/\d+){0,2})',
  );
  static final RegExp _rx97 = RegExp(
    r'\b(\w+)\s+(?:connects?\s+)?to\s+(\w+)\s*([sfg])\s*(\d+(?:/\d+){0,2})',
  );
  static final RegExp _rx98 = RegExp(
    r'\b(\w+)\s*([sfg])\s*(\d+(?:/\d+){0,2})\s*(?:connects?\s+to|to)\s+(\w+)\b',
  );
  static final RegExp _rx99 = RegExp(
    r'(\w+)\s*port\s*(\d+)\s+connects?\s*to\s+(\w+)\s*([sfg])\s*(\d+(?:/\d+){0,2})',
  );
  static final RegExp _rx100 = RegExp(
    r'\b([A-Za-z][A-Za-z0-9_]*)\s+is\s+the\s+(?:only\s+)?'
    r'(?:dce|clocking|clock source|clock|time source|provider)\b',
    caseSensitive: false,
  );
  static final RegExp _rx101 = RegExp(r'vlan\s*(\d+)');
  static final RegExp _rx102 = RegExp(
    r'\bvlans?\s*(\d{1,4}(?:\s*(?:,|and|&|\+|\/)\s*\d{1,4}|\s+\d{1,4})+)',
  );
  // A number OF VLANs rather than an ID after the keyword: "3 vlans",
  // "divided into 4 vlans". "vlan 10" is an ID and never matches, and
  // "vlan 10 and 20" is a list - both are read above.
  static final RegExp _vlanCount = RegExp(
    r'(?<![\d.])\b(\d{1,2})\s+vlans\b(?!\s*[:=])',
  );
  static final RegExp _rx103 = RegExp(r'^f0/(\d+)$');
  static final RegExp _rx104 = RegExp(r'^f0/(\d+)$');
  static final RegExp _rx105 = RegExp(
    r'\bgateway\s+(?:address\s+)?(?:is\s+|:\s*)?'
    r'(\d{1,3}(?:\.\d{1,3}){3})',
    caseSensitive: false,
  );
  static final RegExp _rx106 = RegExp(
    r'(\d{1,3}(?:\.\d{1,3}){3})\s*/\s*(\d{1,2})',
  );
  static final RegExp _rx107 = RegExp(
    r'\b([a-z]+\d{1,3})\b',
    caseSensitive: false,
  );
  static final RegExp _rx108 = RegExp(r'^\d{1,3}(?:\.\d{1,3}){3}$');
  static final RegExp _rx109 = RegExp(
    r'([a-z]+\d{1,3})\s*(?:-|to|through|thru)\s*([a-z]+\d{1,3})\b'
    r'[^.]{0,40}?\b(?:addresses?|ips?)\b\s*[:=]?\s*'
    r'(\.\d{1,3}|\d{1,3}(?:\.\d{1,3}){3})\s*(?:-|to|through|thru)\s*'
    r'(\.\d{1,3}|\d{1,3}(?:\.\d{1,3}){3})'
    // The tail is only the LAN the range sits on, so it stops at the next
    // clause: a brief that writes two ranges in one sentence ("... on the
    // R2 LAN Assign DHCP1-MAIL1 addresses ...") must not have the second
    // range swallowed as part of the first one's hint.
    r'([^.;]*?(?=\band\s+[a-z]+\d|[a-z]+\d{1,3}\s*-|addresses|[.;]|$))',
    caseSensitive: false,
  );
  static final RegExp _rx110 = RegExp(
    r'(\d{1,3}(?:\.\d{1,3}){3}\s*/\s*\d{1,2})',
  );
  static final RegExp _rx111 = RegExp(
    r"\b([a-z][a-z0-9_]*\d{1,3})(?:'s)?\s+(?:is|are|has|have|get|gets|use|uses|"
    r'will be|becomes|reserves?|static(?:\s+ip)?(?:\s+address)?(?:\s+is)?|'
    r'ip(?:\s+address)?\s*(?:is|=|to)?|address\s+is)\s*'
    r'(?:the\s+(?:ip|address)\s+)?'
    r'(\d{1,3}(?:\.\d{1,3}){3})',
    caseSensitive: false,
  );
  static final RegExp _rx112 = RegExp(
    r"\b(?:assign|set|give|configure)\s+([a-z][a-z0-9_]*\d{1,3})(?:'s)?\s+"
    r'(?:ip(?:\s+address)?\s*(?:to|is|=)?\s*)?'
    r'(\d{1,3}(?:\.\d{1,3}){3})',
    caseSensitive: false,
  );
  static final RegExp _rx113 = RegExp(r'\d+$');
  static final RegExp _rx114 = RegExp(
    r'\b(dhcp|dns|https?|web|aaa|tacacs\+?|radius|ftp|email|ntp|tftp|'
    r'syslog)\b[^.;]{0,24}?(\d{1,3}(?:\.\d{1,3}){3})',
    caseSensitive: false,
  );
  static final RegExp _rx115 = RegExp(r'[^\n.]+');
  static final RegExp _rx116 = RegExp(
    r'(?:\b\d{1,2}|\bone|\btwo|\bthree|\bfour|\bfive|\bsix)\s*$',
    caseSensitive: false,
  );
  static final RegExp _rx117 = RegExp(
    r'\bthe other\b|\banother\b|\bone\b[^.]{0,30}\bother\b|'
    r'\bserver\s*\d\b|\beach\b',
    caseSensitive: false,
  );
  static final RegExp _rx118 = RegExp(
    r'\b\d{1,3}\s*(?:servers?|server-pt devices?)\s*:',
    caseSensitive: false,
  );
  static final RegExp _rx119 = RegExp(
    r'(?:dns\s+)?(?:a\s+)?records?\s*[:=-]?\s*(?:for\s+)?([a-z0-9][a-z0-9_.-]*)\s*(?:->|=>|to|=|:)\s*(\d{1,3}(?:\.\d{1,3}){3})',
    caseSensitive: false,
  );
  static final RegExp _rx120 = RegExp(
    r'([a-z0-9][a-z0-9_.-]*)\s*(?:->|=>|=)\s*(\d{1,3}(?:\.\d{1,3}){3})',
    caseSensitive: false,
  );
  static final RegExp _rx121 = RegExp(r'\bhttps\b', caseSensitive: false);
  static final RegExp _rx122 = RegExp(
    r'\bdns\s+(?:server\s+)?(\d{1,3}(?:\.\d{1,3}){3})',
    caseSensitive: false,
  );
  static final RegExp _rx123 = RegExp(
    r'\b(\d{1,4})\s+(?:leases?|clients?)\b',
    caseSensitive: false,
  );
  static final RegExp _rx124 = RegExp(
    r'\blease\s+(?:time\s+)?(\d{1,4})\s+days?\b',
    caseSensitive: false,
  );
  static final RegExp _rx125 = RegExp(
    r'\b([a-z]+\d{1,3})\s+(?:lan|network|subnet)\s+pool\s+'
    r'(?:starting\s+at|start(?:ing)?\s+at|at|from)\s+'
    r'(\d{1,3}(?:\.\d{1,3}){3})(?:\s+(?:to|through|-)\s+(\d{1,3}(?:\.\d{1,3}){3}))?',
    caseSensitive: false,
  );
  static final RegExp _rx126 = RegExp(
    r'\bpool\s+(?:for\s+)?(?:the\s+)?([a-z]+\d{1,3})\s+'
    r'(?:lan|network|subnet)\s+'
    r'(?:from\s+(\d{1,3}(?:\.\d{1,3}){3})(?:\s+(?:to|through|-)\s+(\d{1,3}(?:\.\d{1,3}){3}))?'
    r'|starting\s+at\s+(\d{1,3}(?:\.\d{1,3}){3})(?:\s+(?:to|through|-)\s+(\d{1,3}(?:\.\d{1,3}){3}))?)',
    caseSensitive: false,
  );
  static final RegExp _rx127 = RegExp(
    r'(?:email|mail|ftp|aaa)?\s*domain\s+([a-z0-9][a-z0-9.-]+)',
    caseSensitive: false,
  );
  static final RegExp _rx128 = RegExp(
    r'\bdhcp\s+(?:server\s+)?(?:on|from|by)\s+(r\d+)\b|'
    r'\b(r\d+)\s+(?:provides?|serves?|runs?|hosts?)\s+dhcp',
    caseSensitive: false,
  );
  static final RegExp _rx129 = RegExp(
    'wep(?:\\s+key)?\\s*["\']?([0-9a-f]{5,26})["\']?',
    caseSensitive: false,
  );
  static final RegExp _rx130 = RegExp(r'\b(?:telnet|vty)\b');
  static final RegExp _rx131 = RegExp(
    r'\bboth\b[^.;\n]{0,40}\b(?:ssh|telnet)\b|'
    r'\b(?:ssh|telnet)\b[^.;\n]{0,20}\bboth\b',
  );
  static final RegExp _rx132 = RegExp(
    r'hsrp[^\n.]{0,40}?((?:\d{1,3}\.){3}\d{1,3})',
    caseSensitive: false,
  );
  static final RegExp _rx133 = RegExp(r'[.,;!?]+$');
  static final RegExp _rx134 = RegExp(r'\s+points?\b');
  static final RegExp _rx135 = RegExp(r'^\s+([a-z]+)');
  static final RegExp _rx136 = RegExp(
    r'\bhow\s+many\s+([a-z]+)',
    caseSensitive: false,
  );
  static final RegExp _rx137 = RegExp(
    r'\b(?:more\s+than|over)\s+(\d{1,3})\s+([a-z]+)',
    caseSensitive: false,
  );
  static final RegExp _rx138 = RegExp(
    'ssid\\s*(?:name\\s*)?(["\']?)([a-z0-9_. -]{2,32}?)\\1(?=[\\s,.;]|\\s*(?:with|using|and|key|wep|wpa|hidden|\$))',
    caseSensitive: false,
  );

  final String projectName;
  final List<NetNode> nodes;
  final List<NetLink> links;
  final List<InterfaceAddr> addressing;
  final List<int> vlans;
  final String routing; // static, ospf, eigrp, rip, bgp, none
  final List<String> notes;

  /// Explainability metadata. These are shown to the user before execution.
  final List<String> assumptions;
  final List<String> questions;
  final double confidence;
  final Map<String, List<String>> importedConfigDigests;
  final String planningSource;
  final SecurityIntent security;

  /// Drag positions for the topology canvas, keyed by node name.
  /// A null value means "auto-layout this node". Persisted with the plan.
  final Map<String, Offset?> layout;

  /// Contradictions in the brief the user still has to settle (see
  /// [PlanPrompt]). The UI asks them as popups, never as prose the user has to
  /// notice in a wall of text.
  final List<PlanPrompt> prompts;

  /// Typed per-device configuration (see typed_plan_config.dart): what
  /// each interface explicitly is, which routing instance each router
  /// runs, the ACLs/NAT rules/wireless profiles in force. Empty for
  /// legacy plans — the adapters then derive everything from [routing]
  /// and [security] exactly as before, so old saved plans are unchanged.
  final List<InterfaceConfig> interfaces;
  final List<RoutingInstanceConfig> routingInstances;
  final List<AccessListConfig> accessLists;
  final List<NatRuleConfig> natRules;
  final List<WirelessProfileConfig> wirelessProfiles;

  const NetworkIntent({
    required this.projectName,
    this.nodes = const [],
    this.links = const [],
    this.addressing = const [],
    this.vlans = const [],
    this.routing = 'static',
    this.notes = const [],
    this.assumptions = const [],
    this.questions = const [],
    this.confidence = 0.5,
    this.importedConfigDigests = const {},
    this.planningSource = 'local',
    this.security = const SecurityIntent(),
    this.layout = const {},
    this.prompts = const [],
    this.interfaces = const [],
    this.routingInstances = const [],
    this.accessLists = const [],
    this.natRules = const [],
    this.wirelessProfiles = const [],
  });

  Map<String, dynamic> toJson({bool includeSecrets = true}) => {
    'projectName': projectName,
    'nodes': nodes
        .map((e) => e.toJson(includeSecrets: includeSecrets))
        .toList(),
    'links': links.map((e) => e.toJson()).toList(),
    'addressing': addressing.map((e) => e.toJson()).toList(),
    'vlans': vlans,
    'routing': routing,
    // The notes quote the brief, and a brief carries credentials typed in
    // plain sight. The portable export redacts them again even though the
    // notes are already written redacted, because notes can also arrive from
    // a stored intent, a model reply or an older build.
    'notes': includeSecrets ? notes : notes.map(redactSecrets).toList(),
    'assumptions': assumptions,
    'questions': questions,
    'confidence': confidence,
    if (includeSecrets && importedConfigDigests.isNotEmpty)
      'importedConfigDigests': importedConfigDigests,
    'planningSource': planningSource,
    'security': security.toJson(includeSecrets: includeSecrets),
    if (layout.isNotEmpty)
      'layout': layout.map(
        (k, v) => MapEntry(k, v == null ? null : {'x': v.dx, 'y': v.dy}),
      ),
    if (prompts.isNotEmpty) 'prompts': prompts.map((e) => e.toJson()).toList(),
    if (interfaces.isNotEmpty)
      'interfaces': interfaces
          .map((e) => e.toJson(includeSecrets: includeSecrets))
          .toList(),
    if (routingInstances.isNotEmpty)
      'routingInstances': routingInstances
          .map((e) => e.toJson(includeSecrets: includeSecrets))
          .toList(),
    if (accessLists.isNotEmpty)
      'accessLists': accessLists
          .map((e) => e.toJson(includeSecrets: includeSecrets))
          .toList(),
    if (natRules.isNotEmpty)
      'natRules': natRules
          .map((e) => e.toJson(includeSecrets: includeSecrets))
          .toList(),
    if (wirelessProfiles.isNotEmpty)
      'wirelessProfiles': wirelessProfiles
          .map((e) => e.toJson(includeSecrets: includeSecrets))
          .toList(),
  };

  /// Safe copy for third-party planners.  Credentials remain in the local
  /// intent used for execution, but are not sent in the Gemini prompt.
  Map<String, dynamic> toPlannerJson() => toJson(includeSecrets: false);

  /// A short, stable identity for THIS version of the plan.
  ///
  /// Two plans with the same devices, links, addressing (IPv4 AND IPv6),
  /// management addresses, service settings, routing and requested security
  /// share a revision; any semantic edit changes it. Canvas positions and
  /// parser prose are deliberately left out of this identity. Build actions
  /// also use [buildRevision], which includes the saved drawing and positions.
  ///
  /// The service rules ARE hashed - through the same sanitized copy the
  /// planner export uses, so a password, PSK or token key never enters the
  /// identifier - because the validator reads them: a DHCP pool, a DNS
  /// record or an AAA account edited in place must move the revision, or
  /// the memoized validation keeps serving the previous answer (the cache
  /// is keyed on identity + revision, and identity does not change when the
  /// SAME plan object is edited in place). Keys are sorted recursively, so
  /// two plans carrying the same rules hash the same however they were
  /// built.
  ///
  /// The project name is left out for the same reason: the chat plans the same
  /// brief as `chat` on the model path and as `offline-chat` on the keyless
  /// path, and hashing the name gave one network two revisions. A build card
  /// written by the path that answered was then "stale" against the other
  /// path's copy of the identical plan - the button read "Fix the plan first"
  /// for a plan whose findings had not changed at all, and there was nothing
  /// the user could do about it.
  ///
  /// Semantic summaries and actions read this. Build actions additionally
  /// check [buildRevision], so a drawing-only edit cannot leave an old build
  /// card live against a different artifact layout.
  String get revision {
    final b = StringBuffer()
      ..write('|routing:')
      ..write(routing)
      ..write('|vlans:')
      ..write((vlans.toList()..sort()).join(','));
    for (final n in nodes) {
      final services = n.services.map((s) => s.toLowerCase()).toList()..sort();
      b
        ..write('|n:')
        ..write(n.name)
        ..write('/')
        ..write(n.type)
        ..write('/')
        ..write(n.model ?? '')
        ..write('/')
        ..write(services.join(','));
      if (n.mgmtIp != null && n.mgmtIp!.trim().isNotEmpty) {
        b.write('|mgmt:${n.mgmtIp}');
      }
      if (n.exactModel || n.modules.isNotEmpty) {
        b.write(
          '|hardware:${n.exactModel}:${(n.modules.toList()..sort()).join(',')}',
        );
      }
      if (n.variantKey != null) {
        b.write('|variant:${jsonEncode(n.variantKey)}');
      }
      if (n.serviceRules.isNotEmpty) {
        // Sanitized exactly like the planner export: credential keys never
        // reach the identifier.
        b.write(
          '|rules:${_stableJson(_copyServiceValue(n.serviceRules, false))}',
        );
      }
    }
    for (final l in links) {
      b
        ..write('|l:')
        ..write(l.a)
        ..write(':')
        ..write(l.aIf)
        ..write('-')
        ..write(l.b)
        ..write(':')
        ..write(l.bIf);
      if (l.exactPorts) b.write('|exact:${l.cable ?? 'auto'}:${l.dceEnd}');
    }
    for (final a in addressing) {
      b
        ..write('|a:')
        ..write(a.node)
        ..write(':')
        ..write(a.iface)
        ..write('=')
        ..write(a.ipCidr);
      if (a.ip6Cidr != null && a.ip6Cidr!.trim().isNotEmpty) {
        b.write('|v6:${a.ip6Cidr}');
      }
    }
    b.write('|sec:${jsonEncode(security.toJson(includeSecrets: false))}');
    // Typed per-device config is semantic: a typed-only edit must move
    // the revision or memoized validation serves the stale answer, and
    // secrets (wireless PSKs) must never enter the hash.
    if (interfaces.isNotEmpty) {
      b.write(
        '|ifaces:${_stableJson([for (final e in interfaces) e.toJson(includeSecrets: false)])}',
      );
    }
    if (routingInstances.isNotEmpty) {
      b.write(
        '|routingCfg:${_stableJson([for (final e in routingInstances) e.toJson(includeSecrets: false)])}',
      );
    }
    if (accessLists.isNotEmpty) {
      b.write(
        '|acls:${_stableJson([for (final e in accessLists) e.toJson(includeSecrets: false)])}',
      );
    }
    if (natRules.isNotEmpty) {
      b.write(
        '|nat:${_stableJson([for (final e in natRules) e.toJson(includeSecrets: false)])}',
      );
    }
    if (wirelessProfiles.isNotEmpty) {
      b.write(
        '|wifi:${_stableJson([for (final e in wirelessProfiles) e.toJson(includeSecrets: false)])}',
      );
    }
    return _shortHash(b.toString());
  }

  /// Identity for a build action, including the drawing that the generated
  /// artifact will use. The semantic [revision] intentionally ignores canvas
  /// positions and descriptive notes; a build card cannot, because the saved
  /// drawing style and explicit positions change the artifact.
  String get buildRevision {
    final layoutNotes = notes
        .where(
          (note) =>
              note.trim().toLowerCase().startsWith('layout:') ||
              note.startsWith('rf-plan:'),
        )
        .map((note) => note.trim())
        .toList();
    final positions = <String, dynamic>{};
    for (final name in layout.keys.toList()..sort()) {
      final position = layout[name];
      positions[name] = position == null
          ? null
          : {'x': position.dx, 'y': position.dy};
    }
    return _shortHash(
      '$revision|build-layout:${_stableJson({'notes': layoutNotes, 'positions': positions})}',
    );
  }

  /// JSON with map keys sorted at every depth, so two plans carrying the
  /// same service settings hash the same however the rules were assembled.
  static String _stableJson(dynamic value) {
    if (value is Map) {
      final keys = value.keys.map((k) => '$k').toList()..sort();
      return '{${keys.map((k) => '${jsonEncode(k)}:${_stableJson(value[k])}').join(',')}}';
    }
    if (value is List) {
      return '[${value.map(_stableJson).join(',')}]';
    }
    return jsonEncode(value);
  }

  /// A plan version a person can read: "17 devices, 16 links (revision 3f9a1c02)".
  /// The plan's links with a physically correct cable kind filled in.
  ///
  /// The executor's plan payload is written from this list, so the crossover
  /// decision is made once, in one place, for the offline compiler and the
  /// live run alike. A link that already names its cable - a serial WAN, a
  /// fibre uplink, a crossover asked for by name - is left exactly as it is,
  /// and so is anything whose interfaces are Serial ports (those are wired as
  /// serial whatever the field says).
  ///
  /// The revision does not hash the cable kind, so filling it in cannot
  /// invalidate a build card that is already on screen.
  List<NetLink> get wiredLinks {
    final types = <String, String>{
      for (final n in nodes) n.name.toLowerCase(): n.type.toLowerCase(),
    };
    return [
      for (final l in links)
        if (l.isSerial ||
            !_isCopperCable(l.cable) ||
            (l.exactPorts && l.cable != null))
          l
        else
          NetLink(
            a: l.a,
            aIf: l.aIf,
            b: l.b,
            bIf: l.bIf,
            cable:
                NetLink.pairNeedsCrossover(
                  types[l.a.toLowerCase()] ?? '',
                  types[l.b.toLowerCase()] ?? '',
                )
                ? 'copper-cross'
                : (l.cable ?? 'copper'),
            exactPorts: l.exactPorts,
            dce: l.dce,
          ),
    ];
  }

  static bool _isCopperCable(String? cable) {
    final c = (cable ?? '').trim().toLowerCase();
    return c.isEmpty ||
        c == 'copper' ||
        c == 'straight' ||
        c == 'copper-cross' ||
        c == 'cross' ||
        c == 'crossover';
  }

  String get revisionLabel =>
      '${HumanLanguage.count(nodes.length, 'device')}, '
      '${HumanLanguage.count(links.length, 'link')} (revision $revision)';

  /// FNV-1a, 32-bit, rendered as 8 hex digits. Not a security hash - just a
  /// cheap, stable identity so two different plans cannot look like the same.
  static String _shortHash(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  factory NetworkIntent.fromJson(Map<String, dynamic> j) => NetworkIntent(
    projectName: j['projectName'] as String? ?? 'net',
    nodes: ((j['nodes'] as List?) ?? [])
        .map((e) => NetNode.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    links: ((j['links'] as List?) ?? [])
        .map((e) => NetLink.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    addressing: ((j['addressing'] as List?) ?? [])
        .map((e) => InterfaceAddr.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    vlans: ((j['vlans'] as List?) ?? [])
        .map((e) => (e as num).toInt())
        .toList(),
    routing: j['routing'] as String? ?? 'static',
    notes: ((j['notes'] as List?) ?? []).map((e) => e.toString()).toList(),
    assumptions: ((j['assumptions'] as List?) ?? [])
        .map((e) => e.toString())
        .toList(),
    questions: ((j['questions'] as List?) ?? [])
        .map((e) => e.toString())
        .toList(),
    confidence: ((j['confidence'] as num?)?.toDouble() ?? 0.5).clamp(0.0, 1.0),
    importedConfigDigests: PktConfigPreservation.fromJson(
      j['importedConfigDigests'],
    ),
    planningSource: j['planningSource'] as String? ?? 'local',
    security: SecurityIntent.fromJson(
      Map<String, dynamic>.from((j['security'] as Map?) ?? const {}),
    ),
    layout: ((j['layout'] as Map?) ?? const {}).map(
      (k, v) => MapEntry(
        k.toString(),
        v == null
            ? null
            : Offset(
                ((v as Map)['x'] as num?)?.toDouble() ?? 0,
                ((v)['y'] as num?)?.toDouble() ?? 0,
              ),
      ),
    ),
    prompts: ((j['prompts'] as List?) ?? const [])
        .map((e) => PlanPrompt.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    interfaces: ((j['interfaces'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => InterfaceConfig.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
    routingInstances: ((j['routingInstances'] as List?) ?? const [])
        .whereType<Map>()
        .map(
          (e) => RoutingInstanceConfig.fromJson(Map<String, dynamic>.from(e)),
        )
        .toList(),
    accessLists: ((j['accessLists'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => AccessListConfig.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
    natRules: ((j['natRules'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => NatRuleConfig.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
    wirelessProfiles: ((j['wirelessProfiles'] as List?) ?? const [])
        .whereType<Map>()
        .map(
          (e) => WirelessProfileConfig.fromJson(Map<String, dynamic>.from(e)),
        )
        .toList(),
  );

  NetworkIntent copyWith({
    String? projectName,
    List<NetNode>? nodes,
    List<NetLink>? links,
    List<InterfaceAddr>? addressing,
    List<int>? vlans,
    String? routing,
    List<String>? notes,
    List<String>? assumptions,
    List<String>? questions,
    double? confidence,
    String? planningSource,
    SecurityIntent? security,
    Map<String, Offset?>? layout,
    List<PlanPrompt>? prompts,
    List<InterfaceConfig>? interfaces,
    List<RoutingInstanceConfig>? routingInstances,
    List<AccessListConfig>? accessLists,
    List<NatRuleConfig>? natRules,
    List<WirelessProfileConfig>? wirelessProfiles,
  }) => NetworkIntent(
    projectName: projectName ?? this.projectName,
    nodes: nodes ?? this.nodes,
    links: links ?? this.links,
    addressing: addressing ?? this.addressing,
    vlans: vlans ?? this.vlans,
    routing: routing ?? this.routing,
    notes: notes ?? this.notes,
    assumptions: assumptions ?? this.assumptions,
    questions: questions ?? this.questions,
    confidence: confidence ?? this.confidence,
    importedConfigDigests: importedConfigDigests,
    planningSource: planningSource ?? this.planningSource,
    security: security ?? this.security,
    layout: layout ?? this.layout,
    prompts: prompts ?? this.prompts,
    interfaces: interfaces ?? this.interfaces,
    routingInstances: routingInstances ?? this.routingInstances,
    accessLists: accessLists ?? this.accessLists,
    natRules: natRules ?? this.natRules,
    wirelessProfiles: wirelessProfiles ?? this.wirelessProfiles,
  );

  /// The typed routing instance for [device], if the plan carries one.
  /// Adapters render it in preference to the global [routing] string.
  RoutingInstanceConfig? routingInstanceFor(String device) =>
      routingInstances.where((r) => r.device == device).firstOrNull;

  /// Canonical comparison key for an interface name: long forms and
  /// short forms agree ("Fa0/2", "F0/2" and "FastEthernet0/2" are one
  /// port — the planner writes f0/2 for switch ports while a brief
  /// reader canonicalises to Fa0/2, and the two must meet).
  static String ifaceKey(String iface) {
    var s = iface.toLowerCase().replaceAll(' ', '');
    const longs = {
      'tengigabitethernet': 'te',
      'gigabitethernet': 'gi',
      'fastethernet': 'fa',
      'ethernet': 'eth',
      'serial': 'se',
    };
    for (final e in longs.entries) {
      if (s.startsWith(e.key)) {
        s = '${e.value}${s.substring(e.key.length)}';
        break;
      }
    }
    if (s.startsWith('fa')) s = 'f${s.substring(2)}';
    if (s.startsWith('gi')) s = 'g${s.substring(2)}';
    if (s.startsWith('eth')) s = 'e${s.substring(3)}';
    return s.replaceAll(_rx1, '');
  }

  /// The typed interface config for one device interface, if stated.
  InterfaceConfig? interfaceConfigFor(String device, String iface) => interfaces
      .where((c) => c.device == device && ifaceKey(c.iface) == ifaceKey(iface))
      .firstOrNull;

  /// An OSPF passive port can advertise its network but cannot form a neighbor.
  String? ospfAdjacencyBlock(String device, String iface) {
    if (interfaceConfigFor(device, iface)?.shutdown == true) {
      return '$device $iface is administratively down';
    }
    final policy = routingInstanceFor(device)?.ospfPassive;
    final key = ifaceKey(iface);
    final passive =
        policy?.entries
            .where((e) => ifaceKey(e.key) == key)
            .firstOrNull
            ?.value ??
        policy?['default'] ??
        false;
    return passive ? '$device $iface is passive' : null;
  }

  /// PT model catalog for best-fit selection.
  static const ptRouters = ['4331', '2911', '1941', '4321', '2901', '829'];
  static const ptSwitches = ['2960', '2950', '3560'];

  /// How many FastEthernet ports a Packet Tracer switch model actually has.
  ///
  /// A plan that hands a 24-port switch 32 cables produces a file whose cables
  /// point at interfaces the device does not have, and nothing in the build
  /// path notices.  The count is the "-24" of 2960-24TT, taken from the model
  /// name; a model this does not know is treated as 24, the smallest in the
  /// catalogue, so an unknown device is never assumed to have more.
  static int switchPortCapacity(String? model) {
    final m = (model ?? '').trim().toLowerCase();
    if (m.isEmpty) return 24;
    final match = _rx2.firstMatch(m);
    if (match == null) return 24;
    final n = int.tryParse(match.group(1)!);
    if (n == null || n <= 0) return 24;
    return n;
  }

  /// How many copper Ethernet ports a Packet Tracer ROUTER model actually
  /// has. The planner assigns router interfaces the same way it assigns
  /// switch ports - "2 core routers, 3 access switches and a firewall" asks
  /// one router for a transit, two uplinks and the firewall on an ISR 4331,
  /// which has three - and a plan that hands a router a fourth interface
  /// builds a cable pointing at a port the device does not have. Counts come
  /// from the bundled template catalogue (copper family only: the SFP
  /// slots on an ISR are fiber, and a copper cable cannot land there); a
  /// model the catalogue does not know is treated as 4, the classic ISR
  /// layout, never as more.
  static int routerPortCapacity(String? model) {
    try {
      final device = PacketTracerCatalog.instance.device(model ?? '');
      if (device == null) return 4;
      return device.ports.where((p) => ptPortMedium(p.type) == 'copper').length;
    } catch (_) {
      return 4;
    }
  }

  /// Pick the best PT model for the job from instruction text.
  /// Explicit mention wins ("use 4331"); else best-fit by workload.
  static String bestRouterModel(String lower) {
    for (final m in ptRouters) {
      if (lower.contains(m)) return m;
    }
    if (lower.contains('bgp') ||
        lower.contains('enterprise') ||
        lower.contains('4331')) {
      return '4331'; // ISR 4331: BGP/enterprise throughput
    }
    if (lower.contains('small') ||
        lower.contains('lab only') ||
        lower.contains('budget') ||
        lower.contains('1941')) {
      return '1941'; // small branch/lab
    }
    return '2911'; // default: 3x GE, IOS15, OSPF/EIGRP capable
  }

  static String bestSwitchModel(String lower) {
    for (final m in ptSwitches) {
      if (lower.contains(m)) return m;
    }
    return '2960';
  }

  static bool _looksLikeSecurityBranchLab(String lower) {
    // A brief that STATES DEVICE COUNTS is a specification of a lab, and it is
    // read as one. The profile is a fixed ten-device lab with its own
    // inventory, so letting it win threw the specification away: "Site A with
    // 2 routers, 2 switches, 3 servers and 15 PCs, Site B with 1 router, 1
    // switch, 1 server and 10 PCs" mentions "branch" and "AAA/TACACS+", matched
    // here, and came back as the profile's ten devices - 25 PCs lost. The same
    // hijack made "edit the file and give the branch its own AAA server" a
    // no-op, because the addition re-parsed to the profile and the merge
    // correctly refused to shrink a 33-device lab to ten.
    //
    // The profile briefs ask for CONTROLS ("harden the user ports", "rogue
    // DHCP") and let the app choose the inventory. A brief that counts its own
    // routers and servers has already chosen, and its numbers win.
    if (_rx3.hasMatch(lower)) {
      return false;
    }
    final securityWords =
        lower.contains('ipsec') ||
        lower.contains('site-to-site') ||
        lower.contains('vpn') ||
        lower.contains('tunnel') ||
        lower.contains('tacacs') ||
        lower.contains('radius') ||
        lower.contains('aaa') ||
        lower.contains('centralized authentication') ||
        lower.contains('port security') ||
        lower.contains('user ports') ||
        lower.contains('dhcp snooping') ||
        lower.contains('rogue dhcp') ||
        lower.contains('time-based acl') ||
        lower.contains('extended acl') ||
        lower.contains('network security');
    // A brief that names CONTROLS and no device at all - "harden the network:
    // port security on the user ports, dhcp snooping, ssh instead of telnet
    // and aaa on the vty lines" - has left the inventory to the app, which is
    // what this profile is for. Without this it fell to the generic parser,
    // which built the one server its words named and nothing to attach it to:
    // a 1-device plan with four blocking findings that no reply could clear,
    // because "harden the network" says nothing a repair pass can read.
    return securityWords &&
        (_siteWording.hasMatch(lower) || _namesNoDevice(lower));
  }

  /// Does the brief name a device of its own?  When it does not, there is no
  /// inventory to honour and the app chooses one; when it does, the brief has
  /// already specified the lab and the counts win (see
  /// [_looksLikeSecurityBranchLab]).
  static final RegExp _deviceNoun = RegExp(
    r'\b(routers?|switches|switch|pcs?|computers?|workstations?|hosts?|'
    r'servers?|laptops?|printers?|firewalls?|aps?|access points?|phones?|'
    r'tablets?|smartphones?|clouds?|modems?|sites?|branches|headquarters|hq)\b',
  );

  static bool _namesNoDevice(String lower) => !_deviceNoun.hasMatch(lower);

  /// Where the brief says it is about sites.
  ///
  /// Word boundaries matter here, and not only for tidiness: this used to be
  /// `contains('wan')`, which matches the word **"want"**. So "I want 10 PCs"
  /// plus any one security word (AAA, VPN, tunnel, port security...) was read
  /// as a two-site WAN security lab, and the user's own lab was replaced by
  /// that profile's ten devices. A follow-up that only added AAA was enough to
  /// trigger it.
  static final RegExp _siteWording = RegExp(
    r'\bbranch|\bheadquarters|\bmain office|\bremote office|\bhq|\bbr_|'
    r'\bwans?\b',
  );

  /// Deterministic profile for the common two-site security-lab brief.  The
  /// normal lightweight parser remains unchanged for ordinary labs; this
  /// profile exists because the brief names roles (AAA/DHCP/web/manager)
  /// rather than giving device counts and explicit cables.
  static NetworkIntent _parseSecurityBranchLab(
    String projectName,
    String text,
  ) {
    final lower = text.toLowerCase();
    final routerModel = bestRouterModel(lower);
    final switchModel = bestSwitchModel(lower);
    // The original security profile predates the complete all-features brief
    // and intentionally described only three servers.  Keep that legacy
    // shape for older briefs, but select the full deterministic profile when
    // the request names SRV1 or all-features-lab.
    final isAllFeaturesLab =
        lower.contains('srv1') || lower.contains('all-features-lab');
    String? firstMatch(RegExp pattern) => pattern.firstMatch(text)?.group(1);
    // "08:00-17:00", "9:00 to 17:00", "from 8 until 16", "9 am to 5 pm" and
    // the Arabic connectors a translated brief arrives with.
    //
    // An ADDRESS RANGE is not a time range. "a pool of 192.168.10.100-
    // 192.168.10.200" matched the tail of the two addresses and produced
    // "weekdays 00-19", which the validator then reported as an unsupported
    // office-hours rule the user never asked for - and blocked the build on
    // it. Digits that are part of a dotted address are rejected.
    final hoursMatch = _timeRange(text);
    final wantsManager =
        lower.contains('manager') ||
        lower.contains('management access') ||
        lower.contains('office hours') ||
        lower.contains('office-hours') ||
        lower.contains('work hours') ||
        lower.contains('business hours') ||
        lower.contains('vty');
    // "username labadmin password X", "the username is labadmin and the
    // password is X", "اسم المستخدم labadmin كلمة المرور X" (bridged): all the
    // same request.  Credentials are read from the brief, never invented.
    //
    // Two guards keep a *description* out of this: a bare 'user'/'login' must
    // be followed by an explicit separator (so "user ports ... password" is
    // not a credential), and neither half may be one of the words itself (so
    // "the router asks for username and password" is not one either).
    const credentialStopWords = {
      'name',
      'user',
      'username',
      'password',
      'pass',
      'secret',
      'login',
      'account',
      'and',
      'or',
      'the',
      'with',
    };
    final credentialPattern = _rx4;
    RegExpMatch? credentialMatch;
    // A rejected match must not consume the text it covered: 'the user ports
    // and the password policy' can swallow a real 'username labadmin with
    // password X' sitting inside it, so a rejection re-scans from one
    // character later instead of moving past the whole match.
    var cursor = 0;
    while (cursor < text.length) {
      final m = credentialPattern.firstMatch(text.substring(cursor));
      if (m == null) break;
      final keyword = m.group(1)!.toLowerCase();
      final separator = (m.group(2) ?? '').trim();
      final user = m.group(3)!;
      final pass = m.group(4)!;
      if (keyword == 'user' && separator.isEmpty) {
        cursor += m.start + 1;
        continue;
      }
      if (credentialStopWords.contains(user.toLowerCase()) ||
          credentialStopWords.contains(pass.toLowerCase()) ||
          _rx5.hasMatch('$user$pass')) {
        cursor += m.start + 1;
        continue;
      }
      credentialMatch = m;
      break;
    }
    // Every account the brief states, in the order it says them. The shared
    // reader understands "AAA server with name ibrahim and password X", which
    // the older profile-only pattern below does not.
    final statedAccounts = readCredentials(text);
    final ftpCredentialMatch = _rx6.firstMatch(text);
    final emailDomainMatch = _rx7.firstMatch(text);
    final emailDomain = emailDomainMatch?.group(1)?.replaceFirst(_rx8, '');
    String? key = firstMatch(_rx9);
    key ??= firstMatch(_rx10);
    final nodes = <NetNode>[
      NetNode(
        name: 'HQ_Router',
        type: 'router',
        model: routerModel,
        siteId: 'hq',
      ),
      NetNode(
        name: 'BR_Router',
        type: 'router',
        model: routerModel,
        siteId: 'branch',
      ),
      NetNode(
        name: 'HQ_Switch',
        type: 'switch',
        model: switchModel,
        siteId: 'hq',
      ),
      NetNode(
        name: 'BR_Switch',
        type: 'switch',
        model: switchModel,
        siteId: 'branch',
      ),
      const NetNode(
        name: 'AAA1',
        type: 'server',
        model: 'Server-PT',
        siteId: 'hq',
        services: ['aaa'],
      ),
      NetNode(
        name: 'DHCP1',
        type: 'server',
        model: 'Server-PT',
        siteId: 'hq',
        services: isAllFeaturesLab ? const ['dhcp'] : const ['dhcp', 'dns'],
      ),
      NetNode(
        name: 'WEB1',
        type: 'server',
        model: 'Server-PT',
        siteId: 'hq',
        services: ['http'],
        serviceRules: isAllFeaturesLab
            ? const {
                'http': {'https': true},
              }
            : const {},
      ),
      if (isAllFeaturesLab)
        NetNode(
          name: 'SRV1',
          type: 'server',
          model: 'Server-PT',
          siteId: 'hq',
          services: const ['dns', 'ftp', 'email', 'ntp', 'tftp'],
          serviceRules: {
            'dns': {
              'records': const [
                {'name': 'hq-router.lab', 'address': '192.168.1.1'},
                {'name': 'br-router.lab', 'address': '192.168.2.1'},
                {'name': 'web.lab', 'address': '192.168.1.102'},
                {'name': 'srv.lab', 'address': '192.168.1.103'},
              ],
            },
            if (ftpCredentialMatch != null)
              'ftp': {
                'users': [
                  {
                    'username': ftpCredentialMatch.group(1),
                    'password': ftpCredentialMatch.group(2),
                  },
                ],
              },
            if (emailDomain != null) 'email': {'domain': emailDomain},
          },
        ),
      const NetNode(name: 'MGR1', type: 'pc', model: 'PC-PT', siteId: 'hq'),
      const NetNode(name: 'HQ_PC1', type: 'pc', model: 'PC-PT', siteId: 'hq'),
      const NetNode(
        name: 'BR_PC1',
        type: 'pc',
        model: 'PC-PT',
        siteId: 'branch',
      ),
    ];
    final links = <NetLink>[
      const NetLink(
        a: 'HQ_Router',
        aIf: 's0/0/0',
        b: 'BR_Router',
        bIf: 's0/0/0',
      ),
      const NetLink(a: 'HQ_Router', aIf: 'g0/0', b: 'HQ_Switch', bIf: 'f0/1'),
      const NetLink(a: 'BR_Router', aIf: 'g0/0', b: 'BR_Switch', bIf: 'f0/1'),
      const NetLink(a: 'HQ_Switch', aIf: 'f0/2', b: 'MGR1', bIf: 'f0'),
      const NetLink(a: 'HQ_Switch', aIf: 'f0/3', b: 'HQ_PC1', bIf: 'f0'),
      const NetLink(a: 'HQ_Switch', aIf: 'f0/4', b: 'AAA1', bIf: 'f0'),
      const NetLink(a: 'HQ_Switch', aIf: 'f0/5', b: 'DHCP1', bIf: 'f0'),
      const NetLink(a: 'HQ_Switch', aIf: 'f0/6', b: 'WEB1', bIf: 'f0'),
      if (isAllFeaturesLab)
        const NetLink(a: 'HQ_Switch', aIf: 'f0/7', b: 'SRV1', bIf: 'f0'),
      const NetLink(a: 'BR_Switch', aIf: 'f0/2', b: 'BR_PC1', bIf: 'f0'),
    ];
    final addressing = <InterfaceAddr>[
      const InterfaceAddr(
        node: 'HQ_Router',
        iface: 's0/0/0',
        ipCidr: '10.1.1.1/30',
      ),
      const InterfaceAddr(
        node: 'BR_Router',
        iface: 's0/0/0',
        ipCidr: '10.1.1.2/30',
      ),
      const InterfaceAddr(
        node: 'HQ_Router',
        iface: 'g0/0',
        ipCidr: '192.168.1.1/24',
      ),
      const InterfaceAddr(
        node: 'BR_Router',
        iface: 'g0/0',
        ipCidr: '192.168.2.1/24',
      ),
      const InterfaceAddr(
        node: 'AAA1',
        iface: 'f0',
        ipCidr: '192.168.1.100/24',
      ),
      const InterfaceAddr(
        node: 'DHCP1',
        iface: 'f0',
        ipCidr: '192.168.1.101/24',
      ),
      const InterfaceAddr(
        node: 'WEB1',
        iface: 'f0',
        ipCidr: '192.168.1.102/24',
      ),
      if (isAllFeaturesLab)
        const InterfaceAddr(
          node: 'SRV1',
          iface: 'f0',
          ipCidr: '192.168.1.103/24',
        ),
      const InterfaceAddr(node: 'MGR1', iface: 'f0', ipCidr: '192.168.1.50/24'),
      const InterfaceAddr(
        node: 'HQ_PC1',
        iface: 'f0',
        ipCidr: '192.168.1.10/24',
      ),
      const InterfaceAddr(
        node: 'BR_PC1',
        iface: 'f0',
        ipCidr: '192.168.2.10/24',
      ),
    ];

    // The hours are stated or they are nothing: a default window is a
    // control the user never asked for, and the validator rightly refuses to
    // enforce it in Packet Tracer, so inventing one only produced a build
    // that could never be unblocked.
    final officeHours = hoursMatch == null
        ? null
        : 'weekdays ${hoursMatch.group(1)!.trim()}-${hoursMatch.group(2)!.trim()}';
    final hasTacacs = _mentionsControl(lower, ['tacacs']);
    final hasRadius = _mentionsControl(lower, ['radius']);
    final hasTelnet = _mentionsControl(lower, ['telnet', 'vty']);
    // Layer-2 security is what the brief asked for even when it names no
    // command: 'secure the access ports' is the same request as
    // 'enable port security on every user port'.
    final layer2Security = _mentionsControl(lower, [
      'layer 2 security',
      'layer-2 security',
      'access ports',
      'user ports',
    ]);
    // Secrets are read from the brief or left open; the profile never invents
    // a password for a device it is about to configure.
    // Named once, because a tunnel the brief never asked for must not also
    // come with a demand for its pre-shared key.
    final wantsIpsec = _mentionsControl(lower, [
      'ipsec',
      'site-to-site',
      'vpn',
      'tunnel',
    ]);
    final security = SecurityIntent(
      portSecurity:
          _mentionsControl(lower, [
            'port security',
            'port-security',
            'sticky mac',
            'mac address',
          ]) ||
          layer2Security,
      dhcpSnooping:
          _mentionsControl(lower, [
            'dhcp snooping',
            'rogue dhcp',
            'fake dhcp',
            'untrusted dhcp',
          ]) ||
          layer2Security,
      dhcpTrustedInterface: 'f0/1',
      aaa: _mentionsControl(lower, ['aaa']) || hasTacacs || hasRadius,
      aaaProtocol: 'tacacs+',
      aaaServer: 'AAA1',
      aaaRouter: 'HQ_Router',
      // Group 3/4 are the account the brief stated; that is the account
      // password, not the shared key (which this profile leaves to the
      // adapters' documented default unless the brief supplies one).
      // The account the brief states, whichever spelling it used. The older
      // profile pattern is tried first; the shared reader covers the forms it
      // does not ("AAA server with name ibrahim and password X").
      // The shared reader understands every label spelling, so it wins when
      // it found something; the older profile pattern is the fallback.
      aaaUsername:
          statedAccounts.firstOrNull?.username ?? credentialMatch?.group(3),
      aaaAccountPassword:
          statedAccounts.firstOrNull?.password ?? credentialMatch?.group(4),
      aaaPassword: resolveAaaKey(
        text,
        statedAccounts.firstOrNull ??
            (credentialMatch == null
                ? null
                : Credential(
                    credentialMatch.group(3)!,
                    credentialMatch.group(4)!,
                    credentialMatch.start,
                    credentialMatch.group(0)!,
                  )),
      ),
      telnet: hasTelnet && !_mentionsControl(lower, ['ssh']),
      // A manager-only VTY rule the brief never asked for is a control the
      // user cannot see, cannot change and cannot clear: the validator
      // reported its time window as unsupported and blocked the build on it.
      // It appears only when the brief actually asks for manager access or
      // states the hours, so every control in the plan is one they requested.
      managerIp: wantsManager ? '192.168.1.50' : null,
      officeHours: officeHours,
      extendedAcl:
          _mentionsControl(lower, ['extended acl']) ||
          (_mentionsControl(lower, ['block']) && lower.contains('branch')),
      branchNetwork: '192.168.2.0/24',
      protectedServerIp: '192.168.1.100',
      allowedWebServerIp: '192.168.1.102',
      ipsecVpn: wantsIpsec,
      ssh: _mentionsControl(lower, ['ssh']),
      spanningTree: _mentionsControl(lower, [
        'spanning-tree',
        'spanning tree',
        'root bridge',
        'rapid-pvst',
      ]),
      enableSecret: _rx11.firstMatch(text)?.group(1),
      vpnPeerA: '10.1.1.1',
      vpnPeerB: '10.1.1.2',
      // Both ends must agree, so the algorithms are explicit rather than
      // left to each side's fallback.
      vpnEncryption: lower.contains('3des') ? '3des' : 'aes',
      vpnHash: lower.contains('md5') ? 'md5' : 'sha',
      vpnPreSharedKey: key,
      vpnLocalNetwork: '192.168.1.0/24',
      vpnRemoteNetwork: '192.168.2.0/24',
      tests: const [
        'HQ manager can reach HQ and branch gateways',
        'Branch client can reach the HQ web server over HTTP',
        'Branch client cannot reach the AAA server',
        'HQ router accepts VTY login only from the manager during office hours',
        'IPSec security associations are established',
        'Port security and DHCP snooping are enabled on both switches',
      ],
    );

    // A rejected AAA leaves no AAA server in the fixed inventory: the
    // profile's AAA1 exists to hold accounts, and a brief that says
    // "no aaa" must not be built one anyway.
    final wantsAaaProfile = _mentionsControl(lower, [
      'aaa',
      'tacacs',
      'radius',
    ]);
    if (!wantsAaaProfile) {
      nodes.removeWhere((n) => n.name == 'AAA1');
      addressing.removeWhere((a) => a.node == 'AAA1');
      links.removeWhere((l) => l.a == 'AAA1' || l.b == 'AAA1');
    }
    final questions = <String>[
      if (credentialMatch == null && statedAccounts.isEmpty)
        'Provide the TACACS+ username and password; they were not supplied, '
            'and the plan never invents a credential.',
      // Only a brief that asked for a tunnel is asked for its key. The old
      // condition fired for every secure brief, so a lab that never mentioned
      // a VPN was told to supply a pre-shared key for a tunnel it never asked
      // to have.
      if (wantsIpsec && key == null)
        'Provide the IPSec pre-shared key; it was not supplied, so the tunnel '
            'is staged but cannot establish.',
    ];
    final assumptions = <String>[
      'One manager PC and one employee PC are placed at HQ, plus one employee PC at the branch because employee counts were not specified.',
      if (wantsAaaProfile)
        'AAA1, DHCP1, and WEB1 are separate servers so each documented role is testable.'
      else
        'DHCP1 and WEB1 are separate servers so each documented role is testable; no AAA server was asked for, so none is placed.',
      'HQ_Switch/BR_Switch user ports are FastEthernet0/2-24; FastEthernet0/1 is the router-facing trusted/uplink port.',
      'DHCP relay is enabled on both router LAN interfaces and DHCP1 serves both LAN pools.',
      'The exact WAN requires Serial0/0/0 on both routers; if a live 2911 lacks the required serial module, the executor may show a proven spare-port recovery, but the exact-interface validation will fail until the module is installed.',
    ];
    return NetworkIntent(
      projectName: projectName.isEmpty ? 'security-branch-lab' : projectName,
      nodes: nodes,
      links: links,
      addressing: addressing,
      routing: resolveRouting(lower) ?? 'static',
      security: security,
      notes: [
        'Security-lab profile parsed locally from the plain-English requirements.',
        'Execution is staged: topology, base config, services, security controls, then independent tests.',
      ],
      assumptions: assumptions,
      questions: questions,
      confidence: questions.length == 2 ? 0.86 : 0.76,
      planningSource: 'local',
    );
  }

  // --- Offline wording bridge -------------------------------------------
  //
  // The offline planner has no model to rephrase a brief for it, so wording
  // the parser does not literally expect used to produce an empty or wrong
  // plan.  `bridgeBrief` rewrites only the phrases the parser keys on:
  // Arabic words into their English equivalents, Arabic-Indic digits into
  // 0-9, "192.168.1.1 255.255.255.0" into "192.168.1.1/24" and
  // "two routers" into "2 routers".  Everything else passes through as-is,
  // and Latin case is preserved (a password's case must survive).

  /// Right-to-left marks, tashkeel, and the Arabic letters that have several
  /// spellings (أ/إ/آ -> ا, ى -> ي, ة -> ه), folded so one table entry
  /// matches every way a brief may be written.
  static final RegExp roleServerLabel = RegExp(
    r'\b(?:DHCP|DNS|WEB|HTTP|HTTPS|AAA|TACACS|RADIUS|FTP|MAIL|EMAIL|SMTP|'
    r'POP3|NTP|TFTP|SNMP|SYSLOG|PRP|VM|IOT|PRINTER)\d{1,2}\b',
    caseSensitive: false,
  );

  /// The servers a brief names instead of counting, in the order it listed
  /// them: "six Server-PT devices: DHCP1, DNS1, WEB1, AAA1, FTP1 and MAIL1".
  ///
  /// Generic SRV1..SRVn loses the only name the later steps have: the
  /// Services tab owner, the DHCP relay target, the AAA server, the address
  /// a DNS record points at. The user's own names are kept, and everything
  /// downstream reads them instead of a position.
  static List<String> namedServerLabels(String text) {
    final out = <String>[];
    for (final m in roleServerLabel.allMatches(text)) {
      final name = m.group(0)!;
      if (!out.any((n) => n.toLowerCase() == name.toLowerCase())) {
        out.add(name.toUpperCase());
      }
    }
    return out;
  }

  /// What the chat's standing plan becomes after one more turn.
  ///
  /// A follow-up that names no device ("ok build the packet tracer file",
  /// "now add port security") keeps [previous], the plan parsed from the
  /// user's real request: [parseSimple]'s empty-brief fallback would
  /// otherwise invent a fresh router+switch lab and silently replace it. A
  /// brief that DOES name devices is a new or extended request and re-plans.
  static NetworkIntent planAfterFollowUp({
    required NetworkIntent? previous,
    required NetworkIntent parsed,
    required String brief,
  }) {
    final namesDevices = namesAnyDeviceIn(brief.toLowerCase());
    if (previous != null &&
        previous.nodes.isNotEmpty &&
        !namesDevices &&
        parsed.nodes.length <= previous.nodes.length) {
      return previous;
    }
    return parsed;
  }

  /// A follow-up that asks to *change the standing plan* rather than for more
  /// devices: "use ospf instead", "switch to static routing".
  ///
  /// [planAfterFollowUp] keeps [previous] for any brief that names no device,
  /// which is right for "ok build the file" - but it also swallowed a protocol
  /// request, so the offline assistant's own advice ("say \"use ospf\" to
  /// switch") did nothing, and the user watched the same static plan come
  /// back. This applies the one change the plan can absorb without re-planning
  /// the topology.
  ///
  /// Returns null when the brief is not such a change, so the caller keeps its
  /// existing behaviour.
  static NetworkIntent? applyFollowUpChange({
    required NetworkIntent? previous,
    required String brief,
  }) {
    if (previous == null || previous.nodes.isEmpty) return null;
    final t = brief.toLowerCase();
    // Naming devices is a re-plan, not a tweak: leave it to the parser.
    if (namesAnyDeviceIn(t)) return null;
    // "remove ospf", "drop eigrp": the protocol the lab runs is the object
    // of a removal and nothing is asked for in its place, so the lab goes
    // back to static routing. Until now the sentence selected no protocol,
    // so this returned null and the plan came back unchanged.
    if (_removalVerb.hasMatch(t) &&
        previous.routing != 'static' &&
        resolveRouting(t) == null &&
        RegExp('\\b${RegExp.escape(previous.routing)}\\b').hasMatch(t)) {
      final json = previous.toJson();
      final removed = previous.routing;
      json['routing'] = 'static';
      json['notes'] = <String>[
        ...previous.notes,
        'Routing set to static from the conversation: $removed removed.',
      ];
      try {
        return NetworkIntent.fromJson(json);
      } catch (_) {
        return null;
      }
    }
    final asksToChange = _rx12.hasMatch(t);
    if (!asksToChange) return null;
    final protocol = resolveRouting(t);
    if (protocol == null || protocol == previous.routing) return null;
    final json = previous.toJson();
    json['routing'] = protocol;
    json['notes'] = <String>[
      ...previous.notes,
      'Routing set to $protocol from the conversation.',
    ];
    try {
      return NetworkIntent.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  /// The routing protocol a brief asks for, with negation and replacement
  /// read correctly: "not OSPF; use EIGRP" is EIGRP, "use OSPF instead of
  /// EIGRP" is OSPF, "use RIP instead of static" is RIP, and a protocol said
  /// only to reject it ("no ospf") selects nothing.
  ///
  /// Null when the brief said nothing positive about routing; callers keep
  /// their own default (static) in that case.
  static String? resolveRouting(String lower) {
    // Technical words inside a name, quoted value or credential are data,
    // not routing decisions. Mask them without changing the clause offsets.
    lower = lower.replaceAllMapped(
      _rx13,
      (match) => ' ' * (match.end - match.start),
    );
    lower = lower.replaceAllMapped(
      _rx14,
      (match) => ' ' * (match.end - match.start),
    );
    final mentions = RoutingConstraintReader.read(lower);
    final positive = mentions.where((mention) => !mention.forbidden).toList();
    if (positive.isEmpty) return null;
    final instructed = positive.where((mention) => mention.instructed).toList();
    return (instructed.isEmpty ? positive : instructed).last.protocol;
  }

  /// Whether [lower] mentions any of [phrases] *positively*: present in a
  /// clause without being negated there. Routing already reads polarity
  /// this way ([RoutingConstraintReader.negatedAt]); the security controls
  /// were presence-based substrings, so "no SSH, use Telnet" enabled SSH
  /// and suppressed Telnet, and "without any AAA" provisioned an AAA
  /// server. A trailing "ssh is not needed" counts as a rejection too.
  static bool _mentionsControl(String lower, List<String> phrases) {
    for (final phrase in phrases) {
      // Not a raw string: the phrase must interpolate (the slots.dart
      // everyday-word patterns document the same trap).
      final pattern = RegExp('\\b${RegExp.escape(phrase)}\\b');
      for (final match in pattern.allMatches(lower)) {
        if (!_controlNegatedBefore(lower, match.start) &&
            !_controlNegatedAfter(lower, match.end)) {
          return true;
        }
      }
    }
    return false;
  }

  /// Clause-local negation for a control mention, like
  /// [RoutingConstraintReader.negatedAt] but reading the shapes control
  /// briefs use: the negation is spent by a trailing "not needed" on the
  /// previous control, and a later action verb starts a fresh positive
  /// ask ("no ssh use telnet"), while "do not use ssh" stays negated
  /// because the verb directly follows the negation.
  static bool _controlNegatedBefore(String lower, int at) {
    final prefix = RoutingConstraintReader.clausePrefix(lower, at);
    final negative = _rx15.allMatches(prefix).lastOrNull;
    if (negative == null) return false;
    final tail = prefix.substring(negative.end);
    // "instead of" binds only to the next noun: in "ssh instead of
    // telnet and aaa", telnet is rejected but aaa (after the "and")
    // is a fresh positive ask.
    final negativeText = negative.group(0)!.toLowerCase();
    if (negativeText == 'instead of' || negativeText == 'rather than') {
      return !tail.contains(' and ');
    }
    if (_rx16.hasMatch(tail)) {
      return false;
    }
    final action = _rx17;
    if (action.matchAsPrefix(tail.trimLeft()) != null) return true;
    if (action.hasMatch(tail)) return false;
    return !_rx18.hasMatch(tail);
  }

  /// The logical topology shape a brief asks for, if it names one.
  /// "Mesh wifi" is a wireless product, not a cabling shape, and a bare
  /// "ring" only counts with a topology noun or a joining phrase beside
  /// it, so switch-stack rings and jewellery stay out of the cabling.
  static String? _topologyShapeOf(String lower) {
    // A shape word under a negation in its own sentence is refused,
    // not requested: "not a ring - star, please" must not close the
    // loop it just ruled out.
    bool negatedAt(int start) {
      var from = 0;
      if (start > 0) {
        for (final sep in const ['.', ';', '\n']) {
          final i = lower.lastIndexOf(sep, start - 1);
          if (i + 1 > from) from = i + 1;
        }
      }
      final head = lower.substring(from, start);
      return _rx19.hasMatch(head);
    }

    String sentenceOf(int at) {
      var from = 0;
      var to = lower.length;
      for (final sep in const ['.', ';', '\n']) {
        if (at > 0) {
          final beforeSep = lower.lastIndexOf(sep, at - 1);
          if (beforeSep + 1 > from) from = beforeSep + 1;
        }
        final afterSep = lower.indexOf(sep, at);
        if (afterSep >= 0 && afterSep < to) to = afterSep;
      }
      return lower.substring(from, to);
    }

    String? firstPositive(RegExp pattern, {bool meshWifiExclusion = false}) {
      for (final m in pattern.allMatches(lower)) {
        if (negatedAt(m.start)) continue;
        // "mesh wifi" is a wireless product, not a cabling shape -
        // judged in the match's own sentence, so a brief asking for
        // both a mesh topology and mesh wifi keeps its mesh.
        if (meshWifiExclusion) {
          final sentence = sentenceOf(m.start);
          if (sentence.contains('wifi') || sentence.contains('wi-fi')) {
            continue;
          }
        }
        return pattern.pattern;
      }
      return null;
    }

    if (firstPositive(_rx20, meshWifiExclusion: true) != null) {
      return 'mesh';
    }
    if (firstPositive(_rx21) != null) {
      return 'ring';
    }
    if (firstPositive(_rx22) != null) {
      return 'bus';
    }
    if (firstPositive(_rx23) != null) {
      return 'chain';
    }
    return null;
  }

  /// Typed per-device config read off a brief: interface actions scoped
  /// by the device named beside them ("shutdown Fa0/3 on SW1", "put SW1
  /// Fa0/2 in vlan 20"), routing-instance parameters the brief states
  /// (OSPF process/areas, EIGRP/BGP numbers, a named static route), and
  /// wireless profiles lifted from the service rules the planner already
  /// built. Conservative by design: an action with no device named in
  /// its clause is not guessed at.
  static ({
    List<InterfaceConfig> interfaces,
    List<RoutingInstanceConfig> routingInstances,
    List<WirelessProfileConfig> wirelessProfiles,
    List<NatRuleConfig> natRules,
  })
  _typedConfigsFromBrief({
    required String text,
    required List<NetNode> nodes,
    required List<InterfaceAddr> addressing,
    required String routing,
  }) {
    final lower = text.toLowerCase();
    String canonicalIface(String device, String raw) {
      final normalized = raw.toLowerCase().replaceAll(' ', '');
      for (final row in addressing) {
        if (row.node.toLowerCase() != device.toLowerCase()) continue;
        if (ifaceKey(row.iface) == ifaceKey(raw)) {
          return row.iface;
        }
      }
      const prefixes = {
        'fa': 'Fa',
        'gi': 'Gi',
        'eth': 'Eth',
        'te': 'Te',
        'se': 'Se',
        's': 'S',
        'g': 'G',
      };
      final match = _rx24.firstMatch(normalized);
      if (match == null) return raw.trim();
      final prefix = prefixes[match.group(1)!] ?? match.group(1)!;
      return '$prefix${match.group(2)!}';
    }

    /// The device named nearest to a match inside its own clause —
    /// before it ("SW1 Fa0/2 in vlan 20") or after it ("shutdown Fa0/3
    /// on SW1", "static route ... via ... on R1").
    String? deviceNear(String clauseLower, int start, int end) {
      // Sentence bounds, with one correction: a dot between digits is
      // inside an IP address ("...route via 203.0.113.1 and a static
      // route..."), not a sentence end - treating it as one pushed
      // the named router outside the window and lost the route.
      bool isDigitAt(int i) =>
          i >= 0 &&
          i < clauseLower.length &&
          clauseLower.codeUnitAt(i) >= 48 &&
          clauseLower.codeUnitAt(i) <= 57;
      bool isBoundaryAt(int i) {
        final ch = clauseLower[i];
        if (ch == ';' || ch == '\n') return true;
        return ch == '.' && !(isDigitAt(i - 1) && isDigitAt(i + 1));
      }

      var lo = 0;
      var hi = clauseLower.length;
      for (var i = 0; i < start && i < clauseLower.length; i++) {
        if (isBoundaryAt(i)) lo = i + 1;
      }
      for (var i = end; i < clauseLower.length; i++) {
        if (isBoundaryAt(i)) {
          hi = i;
          break;
        }
      }
      String? best;
      var bestDistance = 1 << 30;
      for (final node in nodes) {
        final name = node.name.toLowerCase();
        var from = lo;
        while (true) {
          final idx = clauseLower.indexOf(name, from);
          if (idx < 0 || idx >= hi) break;
          final distance = idx < start
              ? start - (idx + name.length)
              : idx - end;
          if (distance >= 0 && distance < bestDistance) {
            bestDistance = distance;
            best = node.name;
          }
          from = idx + name.length;
        }
      }
      return best;
    }

    final interfaces = <InterfaceConfig>[];
    final ifacePattern = _rx25;
    // Segments split on sentence ends, commas and "and": an action
    // verb may precede its interface ("shutdown Fa0/3 on SW1") or
    // follow it ("Fa0/3 shutdown"), so actions are read at segment
    // level, scoped by the device named nearest the interface.
    final segments = <String>[];
    var segStart = 0;
    for (final m in _rx26.allMatches(lower)) {
      segments.add(lower.substring(segStart, m.start));
      segStart = m.end;
    }
    segments.add(lower.substring(segStart));
    final flatSegments = <String>[
      for (final segment in segments)
        for (final part in segment.split(_rx27))
          if (part.trim().isNotEmpty) part,
    ];
    var lowerCursor = 0;
    for (final clause in flatSegments) {
      for (final m in ifacePattern.allMatches(clause)) {
        var device = deviceNear(clause, m.start, m.end);
        // The segment split can orphan an interface from its device
        // ("SW1 Fa0/3 is in vlan 20, and Gi0/1 is a trunk...") - fall
        // back to the full text around this interface occurrence.
        final lowerIdx = lower.indexOf(m.group(0)!, lowerCursor);
        if (lowerIdx >= 0) lowerCursor = lowerIdx + m.group(0)!.length;
        if (device == null && lowerIdx >= 0) {
          device = deviceNear(lower, lowerIdx, lowerIdx + m.group(0)!.length);
        }
        if (device == null) continue;
        final tail = clause.substring(m.end);
        bool? shutdown;
        if (_rx28.hasMatch(clause)) {
          shutdown = false;
        } else if (_rx29.hasMatch(clause)) {
          shutdown = true;
        }
        final accessVlan =
            _rx30.firstMatch(tail)?.group(1) ??
            _rx31.firstMatch(clause)?.group(1) ??
            // VLAN before the interface: "put vlan 20 on SW1 Fa0/3".
            _rx32.firstMatch(clause)?.group(1);
        final nativeVlan = _rx33.firstMatch(clause)?.group(1);
        final trunk = _rx34.hasMatch(clause);
        // "Gi0/1 is a trunk allowing VLANs 10 and 20": the segment
        // splitter breaks the list at "and", so the allowed set is
        // read off the full text around this interface instead.
        var trunkAllowed = const <int>[];
        if (trunk) {
          for (final lm in ifacePattern.allMatches(lower)) {
            if (ifaceKey(lm.group(0)!) != ifaceKey(m.group(0)!)) continue;
            final windowEnd = (lm.end + 90).clamp(0, lower.length);
            final window = lower.substring(lm.end, windowEnd);
            final am = _rx35.firstMatch(window);
            if (am != null) {
              trunkAllowed = [
                for (final dm in _rx36.allMatches(am.group(1)!))
                  int.parse(dm.group(0)!),
              ].where((v) => v >= 1 && v <= 4094).toList();
            }
            break;
          }
        }
        if (shutdown == null &&
            accessVlan == null &&
            nativeVlan == null &&
            !trunk) {
          continue;
        }
        final node = nodes.where((n) => n.name == device).firstOrNull;
        interfaces.add(
          InterfaceConfig(
            device: device,
            iface: canonicalIface(device, m.group(0)!),
            mode: trunk || nativeVlan != null
                ? 'trunk'
                : accessVlan != null && node?.type == 'switch'
                ? 'access'
                : null,
            accessVlan: accessVlan == null ? null : int.tryParse(accessVlan),
            nativeVlan: nativeVlan == null ? null : int.tryParse(nativeVlan),
            trunkAllowedVlans: trunkAllowed,
            shutdown: shutdown,
          ),
        );
      }
    }

    final routers = [
      for (final n in nodes)
        if (n.type == 'router') n.name,
    ];
    final routingInstances = <RoutingInstanceConfig>[];
    if (routers.isNotEmpty) {
      switch (routing) {
        case 'ospf':
          final areas = [
            for (final m in _rx37.allMatches(lower)) int.parse(m.group(1)!),
          ];
          final process =
              int.tryParse(
                _rx38.firstMatch(lower)?.group(1) ??
                    _rx38.firstMatch(lower)?.group(2) ??
                    '',
              ) ??
              1;
          for (final r in routers) {
            final assignments = <String, int>{};
            final pattern = RegExp(
              r'\b' +
                  RegExp.escape(r) +
                  r'\s+(?:interface\s+)?((?:gigabitethernet|fastethernet|ethernet|serial|loopback|vlan|gi|fa|ge|eth|se|lo|g|f|s)\s*\d[\d/\.]*)\s+(?:to\s+|in\s+)?area\s+(\d+)\b',
              caseSensitive: false,
            );
            for (final match in pattern.allMatches(text)) {
              final area = int.tryParse(match.group(2)!);
              if (area != null && area <= 4294967295) {
                assignments[canonicalIface(r, match.group(1)!)] = area;
              }
            }
            routingInstances.add(
              RoutingInstanceConfig(
                device: r,
                protocol: 'ospf',
                processId: process,
                ospfAreas: areas,
                ospfInterfaceAreas: assignments,
              ),
            );
          }
        case 'eigrp':
          final asn =
              int.tryParse(_rx39.firstMatch(lower)?.group(1) ?? '') ?? 10;
          for (final r in routers) {
            routingInstances.add(
              RoutingInstanceConfig(
                device: r,
                protocol: 'eigrp',
                autonomousSystem: asn,
              ),
            );
          }
        case 'bgp':
          final asn =
              int.tryParse(_rx40.firstMatch(lower)?.group(1) ?? '') ?? 65001;
          for (final r in routers) {
            routingInstances.add(
              RoutingInstanceConfig(
                device: r,
                protocol: 'bgp',
                autonomousSystem: asn,
              ),
            );
          }
        case 'rip':
          for (final r in routers) {
            routingInstances.add(
              RoutingInstanceConfig(device: r, protocol: 'rip'),
            );
          }
      }
      // A static route named with its router becomes that router's typed
      // instance even in a dynamic-routing plan. Forms read: the plain
      // "static route <net> via <hop>", "static route TO <net> via",
      // a default route ("default route via..."), and the CLI form
      // "ip route <net> <mask> <hop>".
      final byDevice = <String, List<StaticRouteConfig>>{};
      void addRoute(String device, StaticRouteConfig route) {
        final list = byDevice.putIfAbsent(device, () => []);
        if (!list.any(
          (r) =>
              r.prefix == route.prefix &&
              r.prefixLength == route.prefixLength &&
              r.nextHop == route.nextHop,
        )) {
          list.add(route);
        }
      }

      for (final m in _rx41.allMatches(lower)) {
        final device = deviceNear(lower, m.start, m.end);
        if (device == null || !routers.contains(device)) continue;
        addRoute(
          device,
          StaticRouteConfig(
            prefix: m.group(1)!,
            prefixLength: int.tryParse(m.group(2) ?? '') ?? 24,
            nextHop: m.group(3)!,
          ),
        );
      }
      for (final m in _rx42.allMatches(lower)) {
        final device = deviceNear(lower, m.start, m.end);
        if (device == null || !routers.contains(device)) continue;
        addRoute(
          device,
          StaticRouteConfig(
            prefix: '0.0.0.0',
            prefixLength: 0,
            nextHop: m.group(1)!,
          ),
        );
      }
      for (final m in _rx43.allMatches(lower)) {
        final device = deviceNear(lower, m.start, m.end);
        if (device == null || !routers.contains(device)) continue;
        addRoute(
          device,
          StaticRouteConfig(
            prefix: m.group(1)!,
            prefixLength: _prefixLengthForMask(m.group(2)!),
            nextHop: m.group(3)!,
          ),
        );
      }
      for (final entry in byDevice.entries) {
        final existing = routingInstances
            .where((r) => r.device == entry.key)
            .firstOrNull;
        if (existing == null) {
          routingInstances.add(
            RoutingInstanceConfig(
              device: entry.key,
              protocol: 'static',
              staticRoutes: entry.value,
            ),
          );
        } else {
          routingInstances[routingInstances.indexOf(existing)] = existing
              .copyWith(staticRoutes: entry.value);
        }
      }
    }

    // NAT asks read into typed rules the adapter already renders:
    // "static nat the web server to 203.0.113.10" (inside = the
    // server's planned address, or the first address of an explicit
    // pair), a dynamic pool range, and an explicit "no pat / no nat"
    // refusal (kind 'none': renders nothing itself, and suppresses
    // the adapter's derived edge PAT overload for that router).
    final natRules = <NatRuleConfig>[];
    if (routers.isNotEmpty) {
      String? routerNear(int start, int end) {
        final device = deviceNear(lower, start, end);
        if (device != null && routers.contains(device)) return device;
        return routers.length == 1 ? routers.first : null;
      }

      void addNat(NatRuleConfig rule) {
        if (!natRules.contains(rule)) natRules.add(rule);
      }

      String? serverInsideIp() {
        for (final a in addressing) {
          final node = nodes.where((n) => n.name == a.node).firstOrNull;
          if (node?.type == 'server') return a.ipCidr.split('/').first;
        }
        return null;
      }

      for (final m in _rx44.allMatches(lower)) {
        final device = routerNear(m.start, m.end);
        if (device == null) continue;
        final windowEnd = (m.end + 30).clamp(0, lower.length);
        final window = lower.substring(m.start, windowEnd);
        final ips = _rx45.allMatches(window).map((x) => x.group(0)!).toList();
        final String insideIp;
        final String outsideIp;
        if (ips.length >= 2) {
          insideIp = ips[0];
          outsideIp = ips[1];
        } else {
          final inside = serverInsideIp();
          if (inside == null) continue;
          insideIp = inside;
          outsideIp = ips.first;
        }
        addNat(
          NatRuleConfig(
            device: device,
            kind: 'static',
            inside: insideIp,
            outside: outsideIp,
          ),
        );
      }
      for (final m in _rx46.allMatches(lower)) {
        final device = routerNear(m.start, m.end);
        if (device == null) continue;
        addNat(
          NatRuleConfig(
            device: device,
            kind: 'dynamic',
            inside: '',
            outside: '',
            poolName: 'NATPOOL',
            poolNetwork: '${m.group(1)} ${m.group(2)}',
            poolPrefixLength: 24,
          ),
        );
      }
      final noNat = _rx47.firstMatch(lower);
      if (noNat != null) {
        final device = routerNear(noNat.start, noNat.end) ?? routers.first;
        addNat(
          NatRuleConfig(device: device, kind: 'none', inside: '', outside: ''),
        );
      }
    }

    final wirelessProfiles = <WirelessProfileConfig>[];
    for (final node in nodes) {
      final wl = node.serviceRules['wireless'];
      if (wl is! Map || '${wl['ssid'] ?? ''}'.trim().isEmpty) continue;
      final wpa2 =
          '${wl['wpa2'] ?? ''}'.toLowerCase() == 'true' ||
          '${wl['wpa2'] ?? ''}' == '1' ||
          '${wl['psk'] ?? ''}'.isNotEmpty;
      final wep = '${wl['wep'] ?? ''}'.trim();
      wirelessProfiles.add(
        WirelessProfileConfig(
          device: node.name,
          ssid: '${wl['ssid']}'.trim(),
          security: wpa2
              ? 'wpa2'
              : wep.isNotEmpty
              ? 'wep'
              : 'open',
          psk: '${wl['psk'] ?? ''}'.trim().isEmpty
              ? null
              : '${wl['psk']}'.trim(),
          vlan: (wl['vlan'] as num?)?.toInt(),
        ),
      );
    }

    return (
      interfaces: interfaces,
      routingInstances: routingInstances,
      wirelessProfiles: wirelessProfiles,
      natRules: natRules,
    );
  }

  static bool _controlNegatedAfter(String lower, int end) {
    final stop = lower.indexOf(_rx48, end);
    final window = lower.substring(end, stop < 0 ? lower.length : stop);
    return _rx49.hasMatch(window);
  }

  /// What the chat's standing plan becomes after one more turn, plus the brief
  /// that produced it. One entry point, so the model path and the keyless path
  /// cannot disagree about what the user is building.
  ///
  /// In order:
  ///
  /// * **an addition** - "can we add an AAA server to it as well?", "add 2
  ///   routers and 20 PCs" - re-reads the original request together with the
  ///   new sentence, so the lab that exists survives and the addition lands on
  ///   it. Without this, naming any device in a follow-up handed the parser's
  ///   answer back as the whole plan: "add an AAA server" turned a 13-device
  ///   lab into one server with no links. A brief that also *specifies* the
  ///   lab (cables, addresses, services - see [specificationWording]) is not
  ///   a delta however many times the word "add" appears in it, so repeating
  ///   the same full brief re-plans it instead of doubling every count.
  /// * **a change that names no device** - "use OSPF instead" - is applied to
  ///   the standing plan (see [applyFollowUpChange]).
  /// * **a count correction** - "actually 8 pcs", "no wait, 8" - replaces the
  ///   corrected kinds' counts on the standing lab and keeps every device,
  ///   site, service and rule the correction did not name (see
  ///   [_mergeCountCorrection]).
  /// * **a new or extended request** that names devices - "make it 2 routers
  ///   and 4 PCs" - re-plans, because that is a new lab, not a nudge.
  /// * **anything else** - "ok build the file" - keeps the standing plan: the
  ///   parser's empty-brief fallback would otherwise invent a lab from a nudge.
  static ({NetworkIntent plan, String brief}) followUp({
    required NetworkIntent? previous,
    required String previousBrief,
    required String brief,
    required NetworkIntent parsed,
    String project = 'chat',
  }) {
    final hasStanding = previous != null && previous.nodes.isNotEmpty;
    // A greeting, an acknowledgement or a QUESTION about the lab is not a
    // new specification: "hello" must not seed a default pair into the
    // conversation, and "what about the routers and switches?" - asked to
    // understand - must not silently re-plan over what was discussed.
    if (_readsAsNonPlanning(brief)) {
      return (
        plan: hasStanding ? previous : NetworkIntent(projectName: project),
        brief: previousBrief,
      );
    }
    if (!hasStanding) {
      return (plan: parsed, brief: brief);
    }
    // A named port edit must never resize the inventory or guess a switch.
    final portEdit = RegExp(
      r'^(?:actually[, ]+)?(?:move|change|set|انقل|غير)\s+([\w.-]+)\s+(?:port\s+|منفذ\s+)?([a-z]+[0-9/]+)\s+(?:to|into|الى|إلى)\s+vlan\s*(\d+)(?:[, .]+keep everything else unchanged)?[. ]*$',
      caseSensitive: false,
    ).firstMatch(brief.trim());
    if (portEdit != null) {
      final device = portEdit[1]!.toLowerCase();
      final port = portEdit[2]!.toLowerCase();
      final vlan = int.tryParse(portEdit[3]!);
      final matches = previous.interfaces
          .where(
            (i) =>
                i.device.toLowerCase() == device &&
                i.iface.toLowerCase() == port,
          )
          .toList();
      final ar = RegExp('[ء-ي]').hasMatch(brief);
      if (matches.length != 1 ||
          matches.single.mode != 'access' ||
          vlan == null ||
          vlan < 1 ||
          vlan > 4094 ||
          !previous.vlans.contains(vlan)) {
        final question = ar
            ? 'حدد منفذ وصول موجود ورقم VLAN موجود في الخطة.'
            : 'Which existing access port and planned VLAN should I use for ${portEdit[1]} ${portEdit[2]}?';
        return (
          plan: previous.copyWith(
            questions: {...previous.questions, question}.toList(),
          ),
          brief: previousBrief,
        );
      }
      return (
        plan: previous.copyWith(
          interfaces: [
            for (final i in previous.interfaces)
              identical(i, matches.single) ? i.copyWith(accessVlan: vlan) : i,
          ],
        ),
        brief: '$previousBrief\n$brief',
      );
    }
    // A cabling-only turn edits the existing inventory, not a fresh parse of
    // the brief. Reparsing "Connect PC1 to SW1" invented another switch and
    // discarded configured devices when merged as an inventory request.
    final connections = PtBriefRequest.read(brief).connections;
    final connectionOnly =
        connections.isNotEmpty &&
        _rx50.hasMatch(brief) &&
        !_rx51.hasMatch(brief);
    if (connectionOnly) {
      final changed = <NetLink>[];
      final questions = <String>[];
      for (final requested in connections) {
        final a = EndpointReference.resolve(requested.a, previous.nodes);
        final b = EndpointReference.resolve(requested.b, previous.nodes);
        if (a.node == null || b.node == null) {
          questions.add(
            'Name the existing devices for ${requested.a} to ${requested.b}; no inventory or cabling was changed.',
          );
          continue;
        }
        changed.add(
          NetLink.fromJson({
            ...requested.toJson(),
            'a': a.node!.name,
            'b': b.node!.name,
          }),
        );
      }
      if (questions.isNotEmpty) {
        return (
          plan: previous.copyWith(
            questions: {...previous.questions, ...questions}.toList(),
          ),
          brief: previousBrief,
        );
      }
      bool endpoint(String node, String port, String other, String otherPort) =>
          node.toLowerCase() == other.toLowerCase() &&
          ptPortName(port) == ptPortName(otherPort);
      final keep = previous.links.where(
        (old) => !changed.any(
          (next) =>
              endpoint(old.a, old.aIf, next.a, next.aIf) ||
              endpoint(old.a, old.aIf, next.b, next.bIf) ||
              endpoint(old.b, old.bIf, next.a, next.aIf) ||
              endpoint(old.b, old.bIf, next.b, next.bIf),
        ),
      );
      final combined = [
        previousBrief.trim(),
        brief.trim(),
      ].where((s) => s.isNotEmpty).join('\n');
      return (
        plan: previous.copyWith(links: [...keep, ...changed]),
        brief: combined,
      );
    }
    // A replacement and an addition are separate operations, in spoken order.
    final mixed = _rx52.firstMatch(brief);
    if (mixed != null &&
        _countCorrectionCue.hasMatch(brief.substring(0, mixed.start))) {
      final replacement = brief.substring(0, mixed.start).trim();
      final addition = brief.substring(mixed.end).trim();
      final corrected = followUp(
        previous: previous,
        previousBrief: previousBrief,
        brief: replacement,
        parsed: parseSimple(project, replacement),
        project: project,
      );
      return followUp(
        previous: corrected.plan,
        previousBrief: corrected.brief,
        brief: addition,
        parsed: parseSimple(project, addition),
        project: project,
      );
    }
    // AN EDIT OF THE LAB THAT STANDS. "remove 2 pcs", "make it 30 pcs",
    // "change the pcs to 30", "we need 2 more switches" name the lab that
    // exists and change it. Read before the re-plan branch below, which used
    // to answer "remove 2 pcs" with a two-PC lab and threw away everything
    // the conversation had built.
    final inventoryEdit = _applyInventoryEdit(
      previous: previous,
      previousBrief: previousBrief,
      brief: brief,
      project: project,
    );
    if (inventoryEdit != null) return inventoryEdit;
    // "remove ospf from r1": a protocol named for removal with a device as
    // its scope. Routing belongs to the whole lab, so taking it off one
    // router is not planned; nothing is removed, and the user is told what
    // the planner can do instead.
    final scoped = _scopedProtocolRemoval(brief, previous, previousBrief);
    if (scoped != null) return scoped;
    // "we will need more than 1 router and 1 switch and 1 server" states
    // FLOORS, not exact counts: the standing lab grows to meet them and is
    // never shrunk back to the stated minimums (a discussed 2-site network
    // once collapsed to "1 router, 1 switch, 1 server" this way).
    // A count correction ("actually 8 pcs", "no wait, 8") restates a number
    // the conversation already stated, so it is read against the standing
    // lab rather than on its own. It goes BEFORE the growth reading: "no
    // wait, actually more than 8 pcs" corrects an earlier floor instead of
    // being absorbed by one that can only grow.
    final lowerBrief = brief.toLowerCase();
    final statedProtocol = resolveRouting(lowerBrief);
    final negatedRouting = _rx53.hasMatch(lowerBrief);
    ({NetworkIntent plan, String brief}) keepRouting(
      ({NetworkIntent plan, String brief}) out,
    ) {
      if (out.plan.routing == 'static' &&
          previous.routing != 'static' &&
          statedProtocol == null &&
          !negatedRouting) {
        return (
          plan: out.plan.copyWith(routing: previous.routing),
          brief: out.brief,
        );
      }
      return out;
    }

    if (_readsAsCountCorrection(brief)) {
      final corrected = _mergeCountCorrection(
        previous: previous,
        previousBrief: previousBrief,
        brief: brief,
        project: project,
      );
      if (corrected != null) return keepRouting(corrected);
      // Not confidently a correction of this lab - fall through to the
      // growth and naming readings below rather than guess.
    }
    if (_readsAsGrowth(brief)) {
      final merged = _mergeFloor(
        previous: previous,
        previousBrief: previousBrief,
        brief: brief,
        addition: parsed,
        project: project,
      );
      if (merged != null) return keepRouting(merged);
    }
    if (namesAnyDeviceIn(lowerBrief)) {
      if (_readsAsAddition(brief)) {
        final merged = _mergeAddition(
          previous: previous,
          previousBrief: previousBrief,
          brief: brief,
          addition: parsed,
          project: project,
        );
        if (merged != null) return keepRouting(merged);
        // The addition could not be applied without losing what stands, so
        // the lab is kept and the brief is left alone - nothing claims to
        // have changed.
        return (plan: previous, brief: previousBrief);
      }
      // Naming a device kind is not by itself a new lab. "make one server an
      // AAA server and another server as dhcp server" names a server and
      // states no counts, and re-planning it alone collapsed a 17-device lab
      // into that one server - the plan shrank under the user, and the build
      // card then described a network nobody asked for. A brief that names
      // devices but states no counts of its own is read ON TOP of the
      // standing counts, which can only preserve or grow them.
      if (!_briefStatesDeviceCounts(brief)) {
        final merged = _mergeFloor(
          previous: previous,
          previousBrief: previousBrief,
          brief: brief,
          addition: parsed,
          project: project,
        );
        if (merged != null) return keepRouting(merged);
        // The re-read could not be trusted to keep the lab, so the lab that
        // exists is kept and nothing claims to have changed.
        return (plan: previous, brief: previousBrief);
      }
      return keepRouting((plan: parsed, brief: brief));
    }
    final changed = applyFollowUpChange(previous: previous, brief: brief);
    if (changed != null) {
      final base = previousBrief.trim();
      return (plan: changed, brief: base.isEmpty ? brief : '$base $brief');
    }
    // A credential turn the standing lab has been waiting for: the
    // validator's own remedy text says to type 'AAA client name admin
    // password 123', and this fallthrough used to file that sentence under
    // "no device named - keep the plan", dropping the credentials it
    // carried so the finding could never clear.
    final credMerged = _mergeStatedCredentials(
      previous: previous,
      parsed: parsed,
    );
    if (credMerged != null) {
      final base = previousBrief.trim();
      return (plan: credMerged, brief: base.isEmpty ? brief : '$base $brief');
    }
    return (plan: previous, brief: previousBrief);
  }

  /// A protocol named for removal with a device as its scope: "remove ospf
  /// from r1", "drop eigrp on r2". Only when the lab runs that protocol and
  /// the device is one of its own; otherwise the sentence is left to the
  /// other readers.
  static final RegExp _protocolFromDevice = RegExp(
    r'\b(?:remove|removing|removed|delete|deleting|deleted|drop|dropping|'
    r'take\s+out|get\s+rid\s+of|strip\s+out|eliminate|discard)\b'
    r'[\w\s]{0,12}?\b(ospf|eigrp|rip|bgp)\b\s+(?:from|on|off\s+of)\s+'
    r'([a-z]+\d+)\b',
    caseSensitive: false,
  );

  static ({NetworkIntent plan, String brief})? _scopedProtocolRemoval(
    String brief,
    NetworkIntent previous,
    String previousBrief,
  ) {
    final match = _protocolFromDevice.firstMatch(brief);
    if (match == null) return null;
    final protocol = match.group(1)!.toLowerCase();
    final label = match.group(2)!.toLowerCase();
    if (previous.routing != protocol) return null;
    final named = previous.nodes.cast<NetNode?>().firstWhere(
      (node) => node!.name.toLowerCase() == label,
      orElse: () => null,
    );
    if (named == null) return null;
    final question =
        'Taking ${protocol.toUpperCase()} off ${named.name} alone is not planned yet: '
        'routing belongs to the whole lab. Say "remove $protocol" to drop it '
        'everywhere, or keep the plan as it is.';
    return (
      plan: previous.copyWith(
        questions: {...previous.questions, question}.toList(),
      ),
      brief: previousBrief,
    );
  }

  /// Land the credentials a short follow-up states onto the standing lab.
  ///
  /// Only what the lab LACKS: an account on a server that already has one,
  /// or a key on a tunnel that has one, is left alone - re-stating a
  /// credential must never overwrite one the user already gave.
  static NetworkIntent? _mergeStatedCredentials({
    required NetworkIntent previous,
    required NetworkIntent parsed,
  }) {
    final user = (parsed.security.aaaUsername ?? '').trim();
    final pass =
        (parsed.security.aaaAccountPassword ?? parsed.security.aaaPassword)
            ?.trim() ??
        '';
    final psk = (parsed.security.vpnPreSharedKey ?? '').trim();
    if (user.isEmpty && psk.isEmpty) return null;

    var security = previous.security;
    var nodes = previous.nodes;
    var changed = false;

    if (user.isNotEmpty && pass.isNotEmpty) {
      // The server the plan points at, else the node that already runs AAA,
      // else the first server.
      NetNode? server;
      for (final n in nodes) {
        if (n.name == security.aaaServer) {
          server = n;
          break;
        }
      }
      server ??= nodes.cast<NetNode?>().firstWhere(
        (n) =>
            ((n!.serviceRules['aaa'] as Map?)?['users'] as List?)?.isNotEmpty ??
            false ||
                n.services.contains('aaa') ||
                n.name.toUpperCase().startsWith('AAA'),
        orElse: () => null,
      );
      final idx = server == null ? -1 : nodes.indexOf(server);
      if (idx >= 0) {
        final s = server!;
        final rules = Map<String, dynamic>.from(s.serviceRules);
        final aaa = Map<String, dynamic>.from(
          (rules['aaa'] as Map?) ?? const {},
        );
        final users = [...((aaa['users'] as List?) ?? const [])];
        final alreadyListed = users.any(
          (u) => u is Map && '${u['username'] ?? ''}' == user,
        );
        if (!alreadyListed) {
          aaa['users'] = [
            ...users,
            {'username': user, 'password': pass},
          ];
          rules['aaa'] = aaa;
          nodes = [...nodes];
          nodes[idx] = NetNode(
            name: s.name,
            type: s.type,
            model: s.model,
            exactModel: s.exactModel,
            modules: s.modules,
            variantKey: s.variantKey,
            mgmtIp: s.mgmtIp,
            siteId: s.siteId,
            services: s.services,
            serviceRules: rules,
          );
          changed = true;
        }
        if ((security.aaaUsername ?? '').isEmpty) {
          security = security.copyWith(
            aaaUsername: user,
            aaaAccountPassword: pass,
          );
        }
      }
    }

    if (psk.isNotEmpty && (security.vpnPreSharedKey ?? '').trim().isEmpty) {
      security = security.copyWith(vpnPreSharedKey: psk);
      changed = true;
    }

    if (!changed) return null;
    return previous.copyWith(security: security, nodes: nodes);
  }

  // --- edits of the lab that stands ----------------------------------------
  //
  // The whole point of a conversation about a network is that the next
  // sentence is about the SAME network. "remove 2 pcs", "make it 30 pcs",
  // "change the pcs to 30", "we need 2 more switches" are edits of the lab on
  // the table; reading them with the brief parser produced a brand-new lab out
  // of the fragment, so a 24-device network became the two devices the
  // sentence happened to name. These readers decide WHAT the edit changes, and
  // the plan is changed in place instead of being replaced.

  /// Verbs that take something out of the lab. "take r1 out" puts the device
  /// between the verb and its "out", so the words may be up to three apart.
  static final RegExp _removalVerb = RegExp(
    r'\b(?:remove|removing|removed|delete|deleting|deleted|drop|dropping|'
    r'dropped|takes?\s+(?:\w+\s+){0,3}?out|taking\s+(?:\w+\s+){0,3}?out|'
    r'get\s+rid\s+of|strip\s+out|strip\s+(?:\w+\s+){0,3}?out|eliminate|discard|lose)\b',
    caseSensitive: false,
  );

  /// The same verbs as single words, for reading which device a removal
  /// names (see [_readInventoryEdit]). "take" and "rid" stand on their own
  /// because "of" and "out" follow them inside the same phrase.
  static final RegExp _removalWord = RegExp(
    r'^(?:remove|removing|removed|delete|deleting|deleted|drop|dropping|'
    r'dropped|take|takes|taking|strip|rid|eliminate|discard|lose)$',
  );

  /// Words after which a device is where the removal reaches, not what it
  /// takes out: "from r1", "on sw2", "between r1 and r2". "of" is left out
  /// on purpose ("get rid of r1").
  static final RegExp _scopeWord = RegExp(
    r'^(?:from|on|between|into|onto|off|under|over|near|behind|beside|with|'
    r'without|via|through|across|along|against|at|to|than|instead)$',
  );

  /// Verbs and words that put something into it.
  static final RegExp _addVerb = RegExp(
    r'\b(?:add|adding|added|also|plus|include|including|another|more|'
    r'extra|additional|further|give|provision|deploy|stand\s+up)\b',
    caseSensitive: false,
  );

  /// Wording that points at the lab that already stands rather than at a new
  /// one: "it", "them", "the network", or the act of changing it.
  static final RegExp _editCue = RegExp(
    r'\b(?:it|them|the\s+(?:lab|network|topology|design|plan)|'
    r'this\s+(?:lab|network|topology|design|plan)|'
    r'change|changing|update|updating|edit|editing|modify|modifying|'
    r'adjust|adjusting|give\s+it|instead)\b|'
    r'\bmake\s+(?:it|them|the\s+(?:lab|network|plan))\b',
    caseSensitive: false,
  );

  /// A request for a NEW lab replaces the standing one on purpose; it is not
  /// an edit of it, however it is phrased.
  static final RegExp _freshLabWording = RegExp(
    r'\b(?:new\s+(?:network|lab|topology|design|project)|'
    r'start\s+(?:over|again)|from\s+scratch|another\s+(?:network|lab)|'
    r'separate\s+(?:network|lab))\b',
    caseSensitive: false,
  );

  /// Every noun the planner knows for a device kind, mapped back to the kind's
  /// type. Built from [deviceKinds] so "access point", "laptop" and "ec2"
  /// cannot drift from the words the parser itself counts.
  static final Map<String, String> _kindByNoun = () {
    final map = <String, String>{};
    void add(String noun, String type) =>
        map.putIfAbsent(noun.toLowerCase(), () => type);
    for (final kind in deviceKinds) {
      add(kind.type, kind.type);
      add(_pluralNoun(kind.type), kind.type);
      for (final keyword in kind.keywords) {
        add(keyword, kind.type);
        add(_pluralNoun(keyword), kind.type);
      }
    }
    // Everyday plurals the keyword table spells only in the singular.
    add('pcs', 'pc');
    add('computers', 'pc');
    // "10 desktops", "10 end devices", "4 devices": the words a home or
    // office brief actually uses for its endpoints. Counted devices with
    // no other kind named are endpoints - the same default 'users' and
    // 'hosts' already take.
    add('desktop', 'pc');
    add('desktops', 'pc');
    add('end device', 'pc');
    add('end devices', 'pc');
    // Bare "devices" is deliberately absent: an inventory brief totals
    // it over the named kinds, and the slot pipeline reads generic
    // devices only when no endpoint kind was named (see slots.dart).
    add('workstation', 'pc');
    add('workstations', 'pc');
    add('routers', 'router');
    add('switches', 'switch');
    add('servers', 'server');
    add('aps', 'wireless');
    add('access points', 'wireless');
    return map;
  }();

  static String _pluralNoun(String noun) {
    final parts = noun.toLowerCase().split(' ');
    final last = parts.last;
    const esEndings = ['ch', 'sh', 'ss', 's', 'x', 'z'];
    parts[parts.length - 1] = esEndings.any(last.endsWith)
        ? '${last}es'
        : '${last}s';
    return parts.join(' ');
  }

  /// The noun alternation every count pattern is built from, longest first so
  /// "access points" is read whole before "access".
  static final String _kindNouns = () {
    final nouns = _kindByNoun.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    return nouns
        .map((noun) => RegExp.escape(noun).replaceAll(' ', r'\s+'))
        .join('|');
  }();

  /// "2 more switches", "one router", "a server": a number in front of a
  /// kind. Group 2 is the additive marker when the sentence wrote one.
  static final RegExp _countBeforeKind = RegExp(
    '\\b(\\d{1,3}|one|two|three|four|five|six|seven|eight|nine|ten|an|a)\\s+'
    // "5 x pc", "2 × routers": the multiplier cross some people write.
    '(?:x\\s+|×\\s+)?'
    '(more\\s+|additional\\s+|extra\\s+|another\\s+|new\\s+|'
    'of\\s+(?:the\\s+)?)?'
    '($_kindNouns)\\b',
    caseSensitive: false,
  );

  /// "another server", "one more switch" - an addition written without a
  /// number of its own.
  static final RegExp _anotherKind = RegExp(
    r'\b(?:another|an\s+extra|one\s+more)\s+($_kindNouns)\b',
    caseSensitive: false,
  );

  /// "add wifi", "also add wireless": an access point asked for by the name
  /// of the network alone. A longer device phrase after the word is that
  /// other kind's own request ("add a wireless router"), not an access point.
  static final RegExp _bareWifiAdd = RegExp(
    r'\b(?:add|adding|added|also|include|including|plus|give|provision|deploy)'
    r'(?:\s+\w+){0,3}?\s+(?:wifi|wi-fi|wireless|wlan)\b'
    r'(?!\s*[-\s]+(?:routers?|controllers?|clients?|end\s+devices?|'
    r'access\s+points?|aps?|lans?|laptops?|pcs?|printers?|phones?)\b)',
    caseSensitive: false,
  );

  /// "the pcs to 30", "the routers should be 3" - a count stated AFTER the
  /// kind. Old-style model numbers are refused by the three-digit bound, so
  /// "change the switch model to 2960" is not 2960 switches.
  static final RegExp _kindThenCount = RegExp(
    '\\b($_kindNouns)\\s+(?:count\\s+|number\\s+)?'
    '(?:to|should\\s+be|must\\s+be|needs\\s+to\\s+be|is|be|=)\\s*(\\d{1,3})\\b',
    caseSensitive: false,
  );

  /// "make the routers 3", "set the pcs 30".
  static final RegExp _makeKindCount = RegExp(
    '\\b(?:make|set|change|update|turn)\\s+(?:the\\s+|our\\s+|its\\s+)?'
    '($_kindNouns)\\s+(?:to\\s+|into\\s+)?(\\d{1,3})\\b',
    caseSensitive: false,
  );

  static int? _countValue(String raw) {
    final digits = int.tryParse(raw.trim());
    if (digits != null) return digits;
    const words = {
      'a': 1,
      'an': 1,
      'one': 1,
      'two': 2,
      'three': 3,
      'four': 4,
      'five': 5,
      'six': 6,
      'seven': 7,
      'eight': 8,
      'nine': 9,
      'ten': 10,
    };
    return words[raw.toLowerCase()];
  }

  /// Where the clause holding [at] starts. Only punctuation ends a clause:
  /// "remove the old server and add 2 pcs" keeps its verbs in one clause, and
  /// the LAST verb before the number decides what happens to it.
  static int _clauseStart(String lower, int at) {
    var start = 0;
    for (final match in _rx54.allMatches(lower)) {
      if (match.end > at) break;
      start = match.end;
    }
    return start;
  }

  /// What the words in front of [at] ask for: a removal, an addition, or a
  /// restated total.
  ///
  /// Only the sixty characters before the number are read: a verb from an
  /// earlier sentence is not the verb governing this number, and reading it
  /// made "set phone switchports ... VLAN 20 AP client traffic" an addition.
  static String _actionBefore(String lower, int at) {
    final start = _clauseStart(lower, at);
    final prefix = lower.substring(start > at - 60 ? start : at - 60, at);
    var removalAt = -1;
    for (final match in _removalVerb.allMatches(prefix)) {
      removalAt = match.start;
    }
    var addAt = -1;
    for (final match in _addVerb.allMatches(prefix)) {
      addAt = match.start;
    }
    if (removalAt >= 0 && removalAt > addAt) return 'remove';
    if (addAt >= 0) return 'add';
    return 'set';
  }

  /// True when the words around [at] ask to CHANGE a count ("make it 30 pcs",
  /// "3 routers instead") rather than merely mentioning one.
  ///
  /// The cue has to sit next to the number. A whole-clause test read "Set
  /// phone switchports to user access VLAN 10 with voice VLAN 20 AP ..." as
  /// twenty access points, because the word "set" was somewhere in the same
  /// sentence.
  static bool _explicitCountEdit(String lower, int at) {
    final before = lower.substring(at > 60 ? at - 60 : 0, at);
    if (_rx55.hasMatch(before)) {
      return true;
    }
    final after = lower
        .substring(at, at + 40 > lower.length ? lower.length : at + 40)
        .split(_rx54)
        .first;
    return _rx56.hasMatch(after);
  }

  /// The edit an inventory turn asks for, as data: what to take out, what to
  /// put in, and which counts it restates.
  static ({
    Map<String, int> removals,
    Map<String, int> additions,
    Map<String, int> sets,
    Set<String> named,
  })
  _readInventoryEdit(String brief, {Iterable<NetNode> standing = const []}) {
    final lower = brief.toLowerCase();
    final removals = <String, int>{};
    final additions = <String, int>{};
    final sets = <String, int>{};
    final named = <String>{};

    if (standing.isNotEmpty && _removalVerb.hasMatch(lower)) {
      // "remove PC3", "delete SRV1": a device the lab actually has. It has
      // to be the OBJECT of the removal: after "from", "on" or "between" a
      // device is the scope or a companion ("remove ospf from r1" is a
      // routing change, "remove the link between r1 and r2" a cable), and
      // reading it as the object deleted the router.
      final known = {
        for (final node in standing) node.name.toLowerCase(): node.name,
      };
      var inObject = false;
      for (final token in lower.split(_rx57)) {
        if (token.isEmpty) continue;
        if (_removalWord.hasMatch(token)) {
          inObject = true;
        } else if (_scopeWord.hasMatch(token)) {
          inObject = false;
        }
        final name = inObject ? known[token] : null;
        if (name != null) named.add(name);
      }
    }

    for (final match in _countBeforeKind.allMatches(lower)) {
      final value = _countValue(match.group(1)!);
      final type = _kindByNoun[match.group(3)!.replaceAll(_rx58, ' ')];
      if (value == null || type == null) continue;
      final marker = (match.group(2) ?? '').trim();
      final additive = marker.isNotEmpty && !marker.startsWith('of');
      final action = _actionBefore(lower, match.start);
      if (additive || action == 'add') {
        additions[type] = (additions[type] ?? 0) + value;
      } else if (action == 'remove') {
        removals[type] = (removals[type] ?? 0) + value;
      } else if ((_rx59.hasMatch(match.group(1)!) || value > 1) &&
          _explicitCountEdit(lower, match.start)) {
        // A bare "a server" restates nothing, and a count merely mentioned
        // ("VLAN 20 AP client traffic" is not twenty access points) restates
        // nothing either: the clause has to ask for the change.
        sets[type] = value;
      }
    }
    for (final match in _kindThenCount.allMatches(lower)) {
      final value = _countValue(match.group(2)!);
      final type = _kindByNoun[match.group(1)!.replaceAll(_rx58, ' ')];
      if (value == null || type == null) continue;
      sets[type] = value;
    }
    for (final match in _makeKindCount.allMatches(lower)) {
      final value = _countValue(match.group(2)!);
      final type = _kindByNoun[match.group(1)!.replaceAll(_rx58, ' ')];
      if (value == null || type == null) continue;
      sets[type] = value;
    }
    // "another server DNS" names a DIFFERENT existing server to configure,
    // not one more device, when the sentence also names a service.
    final assignsService = _rx60.hasMatch(lower);
    if (!assignsService) {
      for (final match in _anotherKind.allMatches(lower)) {
        final type = _kindByNoun[match.group(1)!.replaceAll(_rx58, ' ')];
        if (type == null) continue;
        additions[type] = (additions[type] ?? 0) + 1;
      }
      // "add wifi", "also add wireless": the network word on its own is one
      // access point. It carries no article or number, so no count pattern
      // above sees it, and the request used to change nothing at all.
      for (final _ in _bareWifiAdd.allMatches(lower)) {
        additions['wireless'] = (additions['wireless'] ?? 0) + 1;
      }
    }
    // "delete the server" / "remove a switch": a kind named for removal with
    // no number of its own means one of it.
    if (_removalVerb.hasMatch(lower)) {
      final namedLines = RegExp(
        '\\b(?:remove|removing|delete|deleting|drop|dropping|'
        'take\\s+out|get\\s+rid\\s+of|strip\\s+out|eliminate|discard)'
        '\\b[\\w\\s,]{0,20}?\\b($_kindNouns)\\b',
        caseSensitive: false,
      ).allMatches(lower);
      for (final match in namedLines) {
        final type = _kindByNoun[match.group(1)!.replaceAll(_rx58, ' ')];
        if (type == null) continue;
        if (removals.containsKey(type) || additions.containsKey(type)) {
          continue;
        }
        removals[type] = 1;
      }
    }
    return (removals: removals, additions: additions, sets: sets, named: named);
  }

  /// The parts of a plan one edit turn may change: the device kinds it resized
  /// or removed, and the devices it named for removal.
  ///
  /// Everything else in the standing lab has to survive the turn. Exposed so
  /// the request coordinator can tell an edit that keeps the network from one
  /// that quietly rebuilds it.
  static ({Set<String> kinds, Set<String> names}) editTargets(
    String brief, {
    Iterable<NetNode> standing = const [],
  }) {
    final read = _readInventoryEdit(brief, standing: standing);
    return (
      kinds: {...read.removals.keys, ...read.additions.keys, ...read.sets.keys},
      names: read.named,
    );
  }

  /// Apply an inventory edit to [previous] instead of re-planning it.
  ///
  /// Returns null when the brief is not an edit of the standing lab, so the
  /// caller keeps its existing behaviour.
  static ({NetworkIntent plan, String brief})? _applyInventoryEdit({
    required NetworkIntent previous,
    required String previousBrief,
    required String brief,
    required String project,
  }) {
    final lower = brief.toLowerCase();
    if (_freshLabWording.hasMatch(lower)) return null;
    // "more than 2 switches" is a FLOOR the lab grows toward, not a count that
    // replaces one - the floor reader owns that turn.
    if (_readsAsGrowth(brief)) return null;
    // A count scoped to a site ("30 PCs at HQ") replaces that site's count and
    // keeps the other sites; the scoped correction reader owns that turn.
    if (_rx61.hasMatch(lower)) {
      return null;
    }
    // When a follow-up states device counts TOGETHER with services, server
    // roles, routing, VLANs, security, or credentials ("make it 20 pc and 2
    // switches and 3 routers and an AAA server ..."), inventory-only editing
    // would drop the server roles and credentials or fail to pin them. Let the
    // full brief re-parse in NetworkIntent.followUp instead.
    final carriesNonInventorySpec = _rx62.hasMatch(lower);
    if (carriesNonInventorySpec && _briefStatesDeviceCounts(brief)) {
      return null;
    }
    // A correction cue ("actually", "no wait") belongs to the correction
    // reader, which also carries services and addressing of its own.
    final correctionTurn =
        _countCorrectionCue.hasMatch(lower) ||
        _makeItCountCorrection.hasMatch(lower) ||
        _notCountCorrection.hasMatch(lower);
    final structural =
        _editCue.hasMatch(lower) ||
        _removalVerb.hasMatch(lower) ||
        _kindThenCount.hasMatch(lower) ||
        _makeKindCount.hasMatch(lower);
    final additive =
        !_rx60.hasMatch(lower) &&
        (_additiveCountWording.hasMatch(lower) ||
            _anotherKind.hasMatch(lower) ||
            _bareWifiAdd.hasMatch(lower));
    if (!structural && !additive) return null;
    if (correctionTurn && !structural) return null;

    final read = _readInventoryEdit(brief, standing: previous.nodes);
    if (read.removals.isEmpty &&
        read.additions.isEmpty &&
        read.sets.isEmpty &&
        read.named.isEmpty) {
      return null;
    }

    var plan = previous;

    int countOf(NetworkIntent p, String type) =>
        p.nodes.where((n) => n.type == type).length;

    /// Take [take] devices of one kind off the end of the plan: the newest
    /// ones, so the remaining PCs stay PC1..PCn.
    NetworkIntent dropKind(NetworkIntent p, String type, int take) {
      final ofKind = p.nodes.where((n) => n.type == type).toList();
      if (ofKind.isEmpty || take <= 0) return p;
      final from = (ofKind.length - take).clamp(0, ofKind.length);
      return _dropNodes(p, {
        for (final node in ofKind.sublist(from)) node.name,
      });
    }

    for (final entry in read.removals.entries) {
      plan = dropKind(plan, entry.key, entry.value);
    }
    if (read.named.isNotEmpty) plan = _dropNodes(plan, read.named);

    final growth = <String, int>{};
    final changed = <String>{};
    for (final entry in read.sets.entries) {
      final current = countOf(plan, entry.key);
      if (entry.value < current) {
        plan = dropKind(plan, entry.key, current - entry.value);
      } else if (entry.value > current) {
        growth[entry.key] = entry.value;
      }
      changed.add(entry.key);
    }
    for (final entry in read.additions.entries) {
      growth[entry.key] = countOf(plan, entry.key) + entry.value;
      changed.add(entry.key);
    }

    if (growth.isNotEmpty) {
      // Adding devices is not just a bigger number: they need names, cables
      // and addresses. The correction reader already grows a standing lab
      // from a cued tally and then verifies every count, so it is used here
      // rather than a second, weaker implementation. The tally pins EVERY
      // kind, not only the grown ones: the re-read starts from the standing
      // brief, and a kind left unpinned would come back at its old count and
      // undo a shrink the same turn asked for.
      final tally = <String>[
        for (final kind in _correctionTallyKinds)
          if (changed.contains(kind) &&
              (growth[kind] ?? countOf(plan, kind)) > 0)
            '${growth[kind] ?? countOf(plan, kind)} '
                '${_correctionKindNoun(kind)}',
      ];
      final grown = _mergeCountCorrection(
        previous: plan,
        previousBrief: previousBrief,
        brief: 'actually ${tally.join(' ')}',
        project: project,
      );
      if (grown != null) plan = grown.plan;
    }

    if (plan.nodes.isEmpty) return null;
    if (identical(plan, previous) &&
        read.removals.isEmpty &&
        read.named.isEmpty &&
        read.sets.isEmpty &&
        read.additions.isEmpty) {
      return null;
    }
    // One turn can ask for two things: "remove the firewall AND use
    // ospf instead of static". The inventory edit owns the removal;
    // a stated routing protocol in the same breath must land too,
    // instead of being dropped with the rest of the sentence.
    if (carriesNonInventorySpec) {
      final protocol = resolveRouting(lower);
      if (protocol != null && protocol != plan.routing) {
        plan = plan.copyWith(routing: protocol);
      }
    }
    return (plan: plan, brief: _pinnedBrief(previousBrief, brief, plan));
  }

  /// [plan] without the named devices, and without the cables, addresses,
  /// canvas positions and security references that pointed at them.
  static NetworkIntent _dropNodes(NetworkIntent plan, Set<String> names) {
    if (names.isEmpty) return plan;
    final gone = {for (final name in names) name.toLowerCase()};
    bool dropped(String name) => gone.contains(name.toLowerCase());

    final security = plan.security.toJson();
    for (final field in const [
      'aaaServer',
      'aaaRouter',
      'vpnPeerA',
      'vpnPeerB',
    ]) {
      final value = security[field];
      if (value is String && dropped(value)) security[field] = null;
    }
    final layout = Map<String, Offset?>.from(plan.layout)
      ..removeWhere((name, _) => dropped(name));

    return plan.copyWith(
      nodes: plan.nodes.where((node) => !dropped(node.name)).toList(),
      links: plan.links
          .where((link) => !dropped(link.a) && !dropped(link.b))
          .toList(),
      addressing: plan.addressing
          .where((address) => !dropped(address.node))
          .toList(),
      layout: layout,
      security: SecurityIntent.fromJson(security),
      interfaces: plan.interfaces
          .where((config) => !dropped(config.device))
          .toList(),
      routingInstances: plan.routingInstances
          .where((config) => !dropped(config.device))
          .toList(),
      accessLists: plan.accessLists
          .where((config) => !dropped(config.device))
          .toList(),
      natRules: plan.natRules
          .where((config) => !dropped(config.device))
          .toList(),
      wirelessProfiles: plan.wirelessProfiles
          .where((config) => !dropped(config.device))
          .toList(),
    );
  }

  /// The standing brief, the words of the edit, and a trailing tally that pins
  /// the counts the lab now has.
  ///
  /// The tally is the format the parser already reads as a correction
  /// ("Global totals: actually 2 routers 2 switches 18 pcs"), so the next
  /// follow-up re-reads this lab instead of the one the edit replaced.
  static String _pinnedBrief(String base, String edit, NetworkIntent plan) {
    final strip = _rx63;
    final tally = <String>[
      for (final kind in _correctionTallyKinds)
        if (plan.nodes.any((node) => node.type == kind))
          '${plan.nodes.where((node) => node.type == kind).length} '
              '${_correctionKindNoun(kind)}',
    ];
    return [
      base.replaceAll(strip, '').trim(),
      edit.replaceAll(strip, '').trim(),
      if (tally.isNotEmpty) 'Global totals: actually ${tally.join(' ')}',
    ].where((part) => part.isNotEmpty).join('. ');
  }

  /// Wording that asks to ADD to what exists rather than to start again.
  /// Deliberately narrow: "with" and "and" appear in fresh requests too, and
  /// reading one of those as an addition would mix two labs together.
  static final RegExp additionWording = RegExp(
    // "its own" is the phrasing people reach for when they mean a SECOND one:
    // "give the branch its own AAA server" asks for a device the lab does not
    // have, and without this the whole request was read as a description and
    // silently dropped. Same for provision/deploy, which name the act of
    // standing something up rather than changing it.
    r'\b(add|adding|also|plus|as well|too|attach|include|along with|'
    r'as an addition|in addition)\b'
    r'|\bits\s+own\b'
    r'|\b(?:provision|deploy|stand\s+up)\b',
  );

  /// Wording that makes a brief a SPECIFICATION of the lab rather than a
  /// delta on top of one: cables, interfaces, addresses, protocols, pools
  /// and service settings.
  ///
  /// A full brief contains "add" inside it more often than not ("add user
  /// netadmin with password ...", "add DHCP relay on R2's LAN interface"),
  /// and the old test - the word 'add' appearing anywhere - merged that whole
  /// specification on top of the plan it already describes: every count was
  /// read twice and a 20-device lab became 40 devices. Such a brief is read
  /// as the request it is, and re-planning it is a no-op.
  static final RegExp specificationWording = RegExp(
    r'\bconnect|\bcabl|\bwir(?:e|ing|es)\b|\binterfac|\bport\s*\d|'
    r'\b\d{1,3}(?:\.\d{1,3}){3}|\baddress|\bassign|\bmask|\bgateway|'
    r'\bospf|\beigrp|\bbgp\b|\bpool|\brelay|\brecord|\bdomain|'
    r'\benable|\bconfigure|\bclock\b',
    caseSensitive: false,
  );

  static bool _readsAsAddition(String brief) {
    final lower = brief.toLowerCase();
    return additionWording.hasMatch(lower) &&
        !specificationWording.hasMatch(lower);
  }

  /// Turns that carry nothing to plan from: greetings, acknowledgements and
  /// questions. They keep the standing plan (or the absence of one) exactly
  /// as it was.
  static final RegExp _socialOnly = RegExp(
    r'^(?:hi|hello|hey|yo|sup|salam|salaam|hola|thanks|thank\s+you|thx|ty|'
    r'ok|okay|k|cool|nice|great|perfect|got\s+it|understood|sounds\s+good|'
    r'good|alright|awesome|will\s+do|continue|go\s+on|more)[.!]*$',
    caseSensitive: false,
  );

  static final RegExp _questionStart = RegExp(
    r'^(?:what|which|how|why|who|when|where|any|should|could|would|is|are|'
    r'do|does|can)\b',
    caseSensitive: false,
  );

  /// Words that mark a how-to / advice question: the assistant answers it
  /// (and the plan stays as it is), whatever other verbs the sentence has.
  static final RegExp _howtoWord = RegExp(
    r'\b(?:recommend|advice|how\s+do\s+i|how\s+can\s+i|'
    r'how\s+does|how\s+would|what\s+is\s+better|whats\s+better|'
    r'difference\s+between|explain)',
    caseSensitive: false,
  );

  /// Verbs that make a question an actionable request ("can we add an AAA
  /// server as well?", "can we use OSPF?") rather than a question about
  /// the lab.
  static final RegExp _changeVerb = RegExp(
    r'\b(?:add|adding|build|create|design|make|set\s?up|connect|configure|'
    r'use|switch\s+to|change|update|apply|enable|set|remove|delete|rename|'
    r'replace|convert|include|attach|edit|revise|update)\b',
    caseSensitive: false,
  );

  /// True when [brief] states device COUNTS ("2 routers", "50 pcs") - the
  /// signal that a message is a specification rather than a question about
  /// the lab.
  static final RegExp _deviceCountWording = RegExp(
    // "layer 3 switch" is a term, not a stated count: without the lookbehind
    // the parser read "3 switch" as one switch and treated the design
    // question as a specification.
    // Exact Packet Tracer inventories often put a model between the count
    // and kind: `3 Cisco 2911 routers`, `4 Catalyst 2960-24TT switches`, or
    // `24 PC-PT PCs`. These are still explicit counts and a complete new
    // specification must replace a standing lab instead of being merged as
    // an uncounted follow-up.
    r'(?<!layer\s)\b\d{1,3}\s*(?:(?:[a-z][a-z0-9.-]*|\d[a-z0-9.-]*)\s+){0,3}'
    r'(?:routers?|switches|switch|pcs?|servers?|'
    r'laptops?|printers?|firewalls?|phones?|tablets?|clouds?|modems?|'
    r'access\s+points?|aps?)\b',
    caseSensitive: false,
  );

  static bool _briefStatesDeviceCounts(String lower) =>
      _deviceCountWording.hasMatch(lower);

  /// True when the message is a greeting/acknowledgement, or a question
  /// that proposes nothing to do: neither is a new lab specification.
  ///
  /// A how-to / advice question ("how do I configure a trunk port?") is
  /// answered and leaves the plan alone. A question that DOES propose an
  /// action ("can we add an AAA server as well?", "can we use OSPF?") or
  /// names counts ("can you build me 2 routers and 4 pcs?") plans as
  /// normal - the first version of this guard swallowed exactly those
  /// follow-ups.
  static bool _readsAsNonPlanning(String brief) {
    final lower = brief.trim().toLowerCase();
    if (lower.isEmpty) return true;
    if (_socialOnly.hasMatch(lower)) return true;
    // An advisory turn (a choice, a size, a comparison or a review) keeps
    // the plan exactly as it is - see [_readsAsAdvice].
    if (_readsAsAdvice(lower)) return true;
    if (NetworkingHelpReader.matches(brief)) return true;
    final questionShaped =
        lower.endsWith('?') || _questionStart.hasMatch(lower);
    if (!questionShaped) return false;
    if (_howtoWord.hasMatch(lower)) return true;
    if (_briefStatesDeviceCounts(lower)) return false;
    if (additionWording.hasMatch(lower)) return false;
    if (_changeVerb.hasMatch(lower)) return false;
    return true;
  }

  /// True when [lower] is an advisory turn whose answer must not touch the
  /// plan.
  ///
  /// A stated count normally makes a request a build - "recommend 2 routers
  /// and 4 pcs" plans - but only when the sentence asks to build. A count
  /// inside a pure question ("what switch do I need for 30 PCs?") is the
  /// SUBJECT of the advice, and answering it must not replace the lab on
  /// the table. Without this, the advice question re-planned the lab it was
  /// asking about, because verbs like "use" read as changes.
  static bool _readsAsAdvice(String lower) {
    if (AdviceIntentReader.read(lower) == AdviceKind.none) return false;
    if (!_briefStatesDeviceCounts(lower)) return true;
    final questionShaped =
        lower.endsWith('?') || _questionStart.hasMatch(lower);
    if (!questionShaped) return false;
    return !_changeVerb.hasMatch(lower) && !additionWording.hasMatch(lower);
  }

  /// True when the brief asks for MORE of something ("more than 1 router",
  /// "over 2 switches") - a floor to grow toward, not a spec to rebuild.
  static bool _readsAsGrowth(String brief) {
    final lower = brief.toLowerCase();
    return _rx64.hasMatch(lower) && _briefStatesDeviceCounts(lower);
  }

  /// A coarse, PUBLIC classification of one brief, for the
  /// message-understanding card. The rules are the same ones the planner
  /// uses to decide whether a turn may touch the plan - one implementation,
  /// not a second opinion.
  ///
  /// Returns one of: empty, social, advice, howto, question, confirm,
  /// growth, addition, build, change, statement.
  static String classifyBrief(String brief) {
    final lower = brief.trim().toLowerCase();
    if (lower.isEmpty) return 'empty';
    if (_socialOnly.hasMatch(lower)) return 'social';
    if (_readsAsAdvice(lower)) return 'advice';
    if (NetworkingHelpReader.matches(brief)) return 'howto';
    final questionShaped =
        lower.endsWith('?') || _questionStart.hasMatch(lower);
    if (questionShaped) {
      if (_howtoWord.hasMatch(lower)) return 'howto';
      if (!_briefStatesDeviceCounts(lower) &&
          !additionWording.hasMatch(lower) &&
          !_changeVerb.hasMatch(lower)) {
        return 'question';
      }
    }
    // "ok build it" / "go ahead, build the file" - agreement with the plan
    // on the table, mirrored from the reply layer's yes-detection.
    if (_rx65.hasMatch(lower)) {
      return 'confirm';
    }
    if (_readsAsGrowth(brief)) return 'growth';
    // "Do not add cloud devices or printers" is a constraint in the brief,
    // not an instruction to append those device kinds to the existing plan.
    // The same distinction drives followUp so the card and plan agree.
    if (_readsAsAddition(brief)) return 'addition';
    if (_briefStatesDeviceCounts(lower)) return 'build';
    if (_changeVerb.hasMatch(lower)) return 'change';
    return 'statement';
  }

  /// The original request and the new sentence, read as one brief.
  ///
  /// "Add" means plus, for every kind the new sentence names: "add 2 switches"
  /// on a one-switch lab is three switches, "add a server" is one more server.
  /// A kind the new sentence does not mention keeps the count it had. The
  /// numbers are written out in front (the parser reads the FIRST count it
  /// sees) while the words of both sentences stay in the brief, because the
  /// roles, VLANs, routing and security come from the text, not from the
  /// counts.

  /// The merged plan's links, with duplicate cables collapsed. Stacked
  /// follow-up merges re-read the brief with its own earlier wording still
  /// inside, and two reads of the same "connected over a serial WAN" landed
  /// the same transit twice - the validator then reported the interface as
  /// used by 2 links. Endpoint pair + interfaces is the identity; the first
  /// cable wins.
  static List<NetLink> dedupeLinks(List<NetLink> links) {
    final seen = <String>{};
    final out = <NetLink>[];
    for (final l in links) {
      final key = l.a.compareTo(l.b) <= 0
          ? '${l.a}|${l.aIf.toLowerCase()}|${l.b}|${l.bIf.toLowerCase()}'
          : '${l.b}|${l.bIf.toLowerCase()}|${l.a}|${l.aIf.toLowerCase()}';
      if (seen.add(key)) out.add(l);
    }
    return out;
  }

  static ({NetworkIntent plan, String brief})? _mergeAddition({
    required NetworkIntent previous,
    required String previousBrief,
    required String brief,
    required NetworkIntent addition,
    required String project,
  }) {
    final base = previousBrief.trim();
    if (base.isEmpty) return null;
    int countOf(NetworkIntent p, String type) =>
        p.nodes.where((n) => n.type == type).length;

    // How many of each kind THIS sentence adds, read from the sentence rather
    // than from the plan it parses into. The parse of an addition can be a
    // whole different lab - "give the branch its own AAA server" mentions
    // "branch" and "AAA" and used to be read as the ten-device security
    // profile - and adding that profile's three servers to a four-server lab
    // grew it to eleven. What the user asked for is one more server.
    final additionLower = brief.toLowerCase();
    final stated = BriefSlotPipeline.extractCounts(
      additionLower,
      brief,
      tinyOfficeDefault: false,
    );
    int mergedCount(String type) {
      final added = stated[type] ?? 0;
      return added == 0
          ? countOf(previous, type)
          : countOf(previous, type) + added;
    }

    final kinds = <String, String>{
      'router': 'routers',
      'switch': 'switches',
      'pc': 'pcs',
      'server': 'servers',
    };
    final counts = <String>[];
    for (final kind in kinds.entries) {
      final n = mergedCount(kind.key);
      // A zero is left out on purpose: writing "0 servers" into the brief
      // would itself look like a mention of a server to the parser.
      if (n > 0) counts.add('$n ${kind.value}');
    }
    // The totals are stated twice, and the second statement is a correction.
    // The merge reads one brief that still contains the ORIGINAL wording, and
    // that wording carries its own numbers - "Site A with 2 routers ... 3
    // Server-PT devices" - which are per-site and therefore ADD to the totals
    // rather than restate them. That grew a four-server lab to nine. A
    // trailing correction discards the per-site tallies and pins each kind to
    // the number this merge decided, while the roles, addressing, routing and
    // security in the original words are all still there to be read.
    final tally = counts.join(' ');
    final combined = '$tally $brief $base actually $tally'.trim();
    final NetworkIntent merged;
    try {
      merged = parseSimple(
        project.trim().isEmpty ? previous.projectName : project,
        combined,
      );
    } catch (_) {
      return null;
    }
    // An addition may change nothing about the topology (AAA is configuration),
    // but it must never shrink the lab: that is the bug this whole path exists
    // to prevent.
    if (merged.nodes.length < previous.nodes.length) return null;
    return (
      plan: merged.copyWith(links: dedupeLinks(merged.links)),
      brief: combined,
    );
  }

  /// The original request and the new "we need more than ..." sentence, read
  /// as one brief with FLOOR counts: every kind keeps at least what the
  /// standing lab already had, raised to the new sentence's minimum where it
  /// asks for more. The lab can only grow.
  static ({NetworkIntent plan, String brief})? _mergeFloor({
    required NetworkIntent previous,
    required String previousBrief,
    required String brief,
    required NetworkIntent addition,
    required String project,
  }) {
    final base = previousBrief.trim();
    if (base.isEmpty) return null;
    int countOf(NetworkIntent p, String type) =>
        p.nodes.where((n) => n.type == type).length;
    int floor(String type) {
      final added = countOf(addition, type);
      final had = countOf(previous, type);
      return added > had ? added : had;
    }

    final kinds = <String, String>{
      'router': 'routers',
      'switch': 'switches',
      'pc': 'pcs',
      'server': 'servers',
    };
    final counts = <String>[];
    for (final kind in kinds.entries) {
      final n = floor(kind.key);
      // A zero is left out on purpose: writing "0 servers" into the brief
      // would itself look like a mention of a server to the parser.
      if (n > 0) counts.add('$n ${kind.value}');
    }
    final combined = '${counts.join(' ')} $brief $base'.trim();
    final NetworkIntent merged;
    try {
      merged = parseSimple(
        project.trim().isEmpty ? previous.projectName : project,
        combined,
      );
    } catch (_) {
      return null;
    }
    // The floor may change configuration (security, routing) but it must
    // never make the lab smaller than it already was.
    if (merged.nodes.length < previous.nodes.length) return null;
    return (
      plan: merged.copyWith(links: dedupeLinks(merged.links)),
      brief: combined,
    );
  }

  /// Wording that marks a number as a CORRECTION of something the
  /// conversation already counted: "actually 8 pcs", "no wait, 8", "rather
  /// 12 PCs". "rather than" is left out on purpose - "8 PCs rather than 6"
  /// is a comparison whose SECOND number is the rejected one, and reading
  /// the cue there would correct the lab to the count the user just
  /// withdrew.
  ///
  /// A leading "no," followed by a count is the same cue: "no, 4 switches"
  /// and "no 4 switches" correct the switch count of the lab on the table.
  /// Neither carried a cue, so the sentence was read as a fresh request and
  /// a 2-router, 2-switch, 4-PC lab became four switches and nothing else.
  /// The word alone stays what it was ("no servers" is an exclusion).
  static final RegExp _countCorrectionCue = RegExp(
    r'\b(?:actually|rather(?!\s+than)|no\s+wait|i\s+mean|i\s+meant|meant|correction)\b'
    r'|(?<!\w)no(?=\s*[,.!?])|(?<!\w)no\s+(?=\d)',
    caseSensitive: false,
  );

  /// A correction cue followed directly by a bare count - "actually 8",
  /// "no wait, 8", "no, 8" - with no device word of its own. An address must
  /// not read as one ("actually 192.168.1.0/24"), so a number that continues
  /// into dotted or slashed form is refused.
  static final RegExp _bareCountCorrection = RegExp(
    r'(?<!\w)(?:(?:actually|rather(?!\s+than)|no\s+wait|i\s+mean|i\s+meant|meant|correction)'
    r'\s*,?|no\s*[,.!]?)\s*(\d{1,3})\b(?!\s*[./]\d)',
    caseSensitive: false,
  );

  /// A leading "no," that opens a correction, for rewriting as the cue it is
  /// (see [_mergeCountCorrection]).
  static final RegExp _leadingNoCue = RegExp(
    r'^\s*no(?!\s+wait\b)\s*[,.!]?\s*',
    caseSensitive: false,
  );

  /// "2 more PCs" is an addition, not a correction - but "more than 8 PCs"
  /// restates a bound, and a cue in front of it ("no wait, actually more
  /// than 8 pcs") makes the new bound a correction of the old one.
  static final RegExp _additiveCountWording = RegExp(
    r'\b(?:extra|additional|further)\b|\bmore\b(?!\s+than)',
    caseSensitive: false,
  );

  /// True when [brief] is a count correction of the standing lab: a
  /// correction cue plus either a bare count or a counted device kind, and
  /// neither addition wording (which has its own reading) nor an additive
  /// count ("2 more PCs", which adds rather than replaces).
  ///
  /// A counted kind is only corrected by a cue IN FRONT of it: "more than 8
  /// pcs, actually" trails its count as an afterthought about the bound,
  /// and correcting the lab down to the count the cue follows would shrink
  /// the lab on a sentence that never asked for that.
  /// Public for the chat's file-intent gate: a turn that reads as a count
  /// correction targets the standing PLAN ("make it 60 PCs" while an
  /// enterprise lab stands), never the .pkt artifact - "it" in that
  /// sentence is the lab, not the file.
  static bool readsAsCountCorrection(String brief) =>
      _readsAsCountCorrection(brief);

  /// "make it 60 PCs", "make them 8 routers" - the pronoun IS the standing
  /// lab, and the count that follows corrects one of its kinds. Detected
  /// separately from the cue words ("actually", "no wait") because this
  /// natural phrasing carries none - and before this shape existed, the
  /// file-edit reader claimed the sentence ("it" looked like the .pkt
  /// artifact) and the correction's fragment replaced an entire enterprise
  /// lab with sixty orphan PCs.
  static final RegExp _makeItCountCorrection = RegExp(
    r'\bmake\s+(?:it|them|the\s+lab|the\s+network)\s+'
    r'\d{1,4}\s*(?:pcs?|computers?|routers?|switch(?:es)?|servers?|'
    r'laptops?|printers?|firewalls?|phones?)\b',
    caseSensitive: false,
  );

  /// "not 99 servers 3 servers", "not 6 access points but 4" - a rejected
  /// count followed by the number that replaces it. This is a correction of
  /// the standing lab's count even though it carries none of the cue words
  /// ("actually", "no wait"), and without it the message was read as a new
  /// specification: a 33-device lab plus "not 99 servers 3 servers AAA, dhcp,
  /// and http" became five devices, the PCs and the second site server gone.
  static final RegExp _notCountCorrection = RegExp(
    r'\bnot\s+\d{1,4}\s*(?:[a-z+-]+\s+){0,3}?'
    r'(?:routers?|switch(?:es)?|pcs?|servers?|laptops?|printers?|firewalls?|'
    r'phones?|access\s+points?)\b[\s\S]{0,40}?\b\d{1,4}\s*'
    r'(?:routers?|switch(?:es)?|pcs?|servers?|laptops?|printers?|'
    r'firewalls?|phones?|access\s+points?)\b',
    caseSensitive: false,
  );

  static bool _readsAsCountCorrection(String brief) {
    final lower = brief.toLowerCase();
    if (_notCountCorrection.hasMatch(lower)) {
      if (_readsAsAddition(brief)) return false;
      if (_additiveCountWording.hasMatch(lower)) return false;
      return true;
    }
    final makeIt = _makeItCountCorrection.firstMatch(lower);
    if (makeIt != null) {
      if (_readsAsAddition(brief)) return false;
      if (_additiveCountWording.hasMatch(lower)) return false;
      // ONE kind corrected ("make it 60 pcs") is a correction of the
      // standing lab. A multi-kind inventory ("make it 2 routers and 4
      // pcs") is the documented RE-PLAN reading: the user is naming the
      // whole new lab, not nudging one count.
      final after = lower.substring(makeIt.end);
      final secondCount = _rx66.hasMatch(after);
      if (!secondCount) return true;
    }
    final cue = _countCorrectionCue.firstMatch(lower);
    if (cue == null) return false;
    if (_readsAsAddition(brief)) return false;
    if (_additiveCountWording.hasMatch(lower)) return false;
    if (_bareCountCorrection.hasMatch(lower)) return true;
    return _deviceCountWording
        .allMatches(lower)
        .any((m) => m.start > cue.start);
  }

  /// The original request and a CORRECTION of one of its counts ("actually
  /// 8 pcs", "no wait, 8"), read as one brief whose corrected kinds land on
  /// the new numbers while everything the correction did not name - devices,
  /// sites, services, addressing, security - is re-read from the original
  /// words exactly as it stands.
  ///
  /// Without this branch both natural correction shapes failed on a
  /// standing lab. A bare count ("actually 8") named no device, so no
  /// reading claimed it and the turn was dropped in silence while the
  /// understood card still reported a correction. A count with a device
  /// word ("actually 8 pcs") re-planned from the fragment alone, which
  /// replaced the whole lab with the fragment's devices: a 13-device
  /// network became eight orphan PCs with no router to hang them on.
  ///
  /// The correction is instead appended to the standing brief as a cued
  /// tally ("..., actually 8 pcs"), the same trailing pin [_mergeAddition]
  /// uses: the parser's own correction rule replaces what the corrected
  /// kind counted before and touches no other kind, and the re-read keeps
  /// the roles, sites, addressing, routing and security written in the
  /// original words.
  ///
  /// The re-read is checked before it is returned: every kind must land on
  /// its expected count - the corrected kinds on the new numbers, every
  /// other kind on the count the standing lab already had - and the re-read
  /// must invent no kind of its own. A re-read that loses or invents a
  /// device (a site structure, a kind the tally cannot name) is discarded
  /// and the historical reading is kept, so this branch can only change the
  /// plan the user asked for, never silently reshape it.
  static ({NetworkIntent plan, String brief})? _mergeCountCorrection({
    required NetworkIntent previous,
    required String previousBrief,
    required String brief,
    required String project,
  }) {
    final base = previousBrief.trim();
    if (base.isEmpty) return null;
    // "no, 4 switches" and "no 4 switches": the leading "no" is the
    // correction cue, not a negation of the count after it. Read as a
    // negation it corrected nothing, and the lab came back with one bare
    // switch. "no wait" is left alone: it is already a cue of its own.
    final text = brief.replaceFirst(_leadingNoCue, 'actually ');
    final lower = text.toLowerCase();
    final stated = BriefSlotPipeline.extractCounts(
      lower,
      text,
      // The tiny-office default would grow a router and a switch out of a
      // correction that names none - the standing lab already has its own.
      tinyOfficeDefault: false,
    );
    // A count scoped to HQ replaces HQ's count, retaining the other sites.
    final scoped = _rx67.firstMatch(lower);
    if (scoped != null) {
      final noun = scoped.group(2)!;
      final type = noun.startsWith('pc')
          ? 'pc'
          : noun.startsWith('router')
          ? 'router'
          : noun.startsWith('switch')
          ? 'switch'
          : 'server';
      final sentences = base.split(_rx68);
      var changed = false;
      final revised = sentences
          .map((sentence) {
            if (!_rx69.hasMatch(sentence)) {
              return sentence;
            }
            final quantity = RegExp(
              '\\b\\d+\\s*${_correctionKindNoun(type)}?\\b',
              caseSensitive: false,
            );
            if (!quantity.hasMatch(sentence)) return sentence;
            changed = true;
            return sentence.replaceFirst(
              quantity,
              '${scoped.group(1)} ${_correctionKindNoun(type)}',
            );
          })
          .join(' ');
      if (changed) return (plan: parseSimple(project, revised), brief: revised);
    }
    final corrected = <String, int>{
      for (final entry in stated.entries)
        if (entry.value > 0) entry.key: entry.value,
    };
    // A bare count ("actually 8") names no kind of its own: it corrects the
    // kind the conversation counted last - the same recency rule the
    // elliptical in-brief correction ("..., actually 8") resolves by.
    if (corrected.isEmpty) {
      final kind = BriefSlotPipeline.lastCountedKind(base.toLowerCase());
      final bare = _bareCountCorrection.firstMatch(lower);
      if (kind == null || bare == null) return null;
      corrected[kind] = int.parse(bare.group(1)!);
    }
    final tally = <String>[];
    final order = [
      ..._correctionTallyKinds,
      ...corrected.keys.where((kind) => !_correctionTallyKinds.contains(kind)),
    ];
    for (final kind in order) {
      final n = corrected[kind];
      if (n == null || n <= 0) continue;
      tally.add('$n ${_correctionKindNoun(kind)}');
    }
    if (tally.isEmpty) return null;
    // The fragment itself rides along (a correction may carry services or
    // addressing of its own - "actually 8 pcs with a web server"), and the
    // tally is written after it so the corrected counts are the LAST cued
    // numbers the re-read sees. The tally joins its kinds without "and":
    // "and" is a clause boundary, and a kind listed in a new clause would
    // lose the correction cue sitting in front of the tally.
    final stripTail = _rx63;
    final baseClean = base.replaceAll(stripTail, '');
    final briefClean = text.trim().replaceAll(stripTail, '');
    final combined =
        '$baseClean. $briefClean. Global totals: actually ${tally.join(' ')}'
            .trim();
    final NetworkIntent merged;
    try {
      merged = parseSimple(
        project.trim().isEmpty ? previous.projectName : project,
        combined,
      );
    } catch (_) {
      return null;
    }
    final expected = <String, int>{};
    for (final node in previous.nodes) {
      expected[node.type] = (expected[node.type] ?? 0) + 1;
    }
    expected.addAll(corrected);
    int countOf(NetworkIntent p, String type) =>
        p.nodes.where((n) => n.type == type).length;
    for (final entry in expected.entries) {
      if (countOf(merged, entry.key) != entry.value) return null;
    }
    for (final node in merged.nodes) {
      if (!expected.containsKey(node.type)) return null;
    }
    return (plan: merged, brief: combined);
  }

  /// The kind order the correction tally is written in, so the same
  /// correction always produces the same brief.
  static const List<String> _correctionTallyKinds = [
    'router',
    'switch',
    'pc',
    'server',
    'laptop',
    'phone',
    'printer',
    'tablet',
    'firewall',
    'wireless',
    'wireless-router',
    'cloud',
    'modem',
  ];

  /// The plural noun a correction tally writes for a device kind, taken
  /// from the kind's own keyword table where possible so the tally says a
  /// phrase the parser counts back ("8 wireless access points" is eight
  /// [DeviceKind]s of type `wireless`).
  static String _correctionKindNoun(String type) {
    const core = <String, String>{
      'router': 'routers',
      'switch': 'switches',
      'pc': 'pcs',
      'server': 'servers',
    };
    final known = core[type];
    if (known != null) return known;
    for (final kind in deviceKinds) {
      if (kind.type != type || kind.keywords.isEmpty) continue;
      final parts = kind.keywords.first.split(' ');
      final last = parts.last;
      const esEndings = ['ch', 'sh', 'ss', 's', 'x', 'z'];
      parts[parts.length - 1] = esEndings.any(last.endsWith)
          ? '${last}es'
          : '${last}s';
      return parts.join(' ');
    }
    return type.endsWith('s') ? type : '${type}s';
  }

  /// What changed between two plans, in the user's own terms - "+1 switch,
  /// routing is now ospf (was static), AAA added". Empty when nothing did.
  ///
  /// The keyless assistant has no model to notice a change, and a person who
  /// asked for one needs to know whether it landed.
  static String planChangeSummary(NetworkIntent? before, NetworkIntent after) {
    if (before == null || before.nodes.isEmpty) return '';
    int count(NetworkIntent p, String type) =>
        p.nodes.where((n) => n.type == type).length;
    final bits = <String>[];
    const labels = {
      'router': 'router',
      'switch': 'switch',
      'pc': 'PC',
      'server': 'server',
    };
    for (final type in const ['router', 'switch', 'pc', 'server']) {
      final d = count(after, type) - count(before, type);
      if (d != 0) bits.add(HumanLanguage.signedCount(d, labels[type]!));
    }
    if (before.routing != after.routing) {
      bits.add('routing is now ${after.routing} (was ${before.routing})');
    }
    final addedVlans = after.vlans
        .where((v) => !before.vlans.contains(v))
        .toList();
    if (addedVlans.isNotEmpty) {
      bits.add(
        '${HumanLanguage.count(addedVlans.length, 'VLAN')} added: '
        '${addedVlans.join(', ')}',
      );
    }
    final removedVlans = before.vlans
        .where((v) => !after.vlans.contains(v))
        .toList();
    if (removedVlans.isNotEmpty) {
      bits.add(
        '${HumanLanguage.count(removedVlans.length, 'VLAN')} removed: '
        '${removedVlans.join(', ')}',
      );
    }
    final wasOn = enabledControls(before.security).toSet();
    final nowOn = enabledControls(after.security).toSet();
    for (final control in nowOn.difference(wasOn)) {
      bits.add('$control added');
    }
    for (final control in wasOn.difference(nowOn)) {
      bits.add('$control removed');
    }
    return bits.join(', ');
  }

  /// The security features a plan actually turns on, named the way a person
  /// would say them. Public so a change can be described without reading the
  /// whole [SecurityIntent].
  static List<String> enabledControls(SecurityIntent s) => [
    if (s.portSecurity) 'port security',
    if (s.dhcpSnooping) 'DHCP snooping',
    if (s.aaa) 'AAA',
    if (s.ssh) 'SSH access',
    // `telnet` is also how the parser marks the VTY lines that AAA
    // authenticates, so it is not listed as a second control when AAA is what
    // turned it on: "AAA added, Telnet access added" read like two decisions
    // when the user made one.
    if (s.telnet && !s.aaa) 'Telnet access',
    if (s.extendedAcl) 'an extended ACL',
    if (s.ipsecVpn) 'an IPsec VPN',
    if (s.etherChannel) 'EtherChannel',
    if (s.hsrp) 'HSRP',
    if (s.spanningTree) 'spanning-tree hardening',
    if (s.interVlanRouting) 'inter-VLAN routing',
    if (s.consolePassword) 'a console password',
    if (s.enableSecret != null && s.enableSecret!.isNotEmpty)
      'an enable secret',
  ];

  /// "PC7" -> ('pc', 7); a word that is not a numbered label -> null.
  static (String, int)? labelRun(String word) {
    final m = _rx70.firstMatch(word.toLowerCase().trim());
    if (m == null) return null;
    final number = int.tryParse(m.group(2)!);
    return number == null ? null : (m.group(1)!, number);
  }

  /// The end devices named in one cabling clause, in the order they were
  /// written: "PC1-PC5" is the run PC1..PC5, "DHCP1, DNS1, WEB1, AAA1, FTP1
  /// and MAIL1" is those six in that order.  Only names the plan really has
  /// are returned - anything else in the clause ("connect", "also", "to") is
  /// not a device.
  static List<String> deviceSpan(String clause, Set<String> known) {
    final words = clause
        .split(_rx71)
        .map((w) => w.toLowerCase().replaceAll(_rx1, ''))
        .where((w) => w.isNotEmpty)
        .toList();
    final out = <String>[];
    for (var i = 0; i < words.length; i++) {
      final here = labelRun(words[i]);
      final next = i + 1 < words.length ? labelRun(words[i + 1]) : null;
      if (here != null &&
          next != null &&
          next.$1 == here.$1 &&
          next.$2 > here.$2 &&
          next.$2 - here.$2 < 128) {
        for (var n = here.$2; n <= next.$2; n++) {
          if (known.contains('${here.$1}$n')) out.add('${here.$1}$n');
        }
        i++;
        continue;
      }
      if (known.contains(words[i])) out.add(words[i]);
    }
    return out;
  }

  /// Expand range cabling into explicit per-device clauses:
  /// "PC1-PC5 to SW1 FastEthernet0/2-0/6" becomes
  /// "PC1 to SW1 f0/2, PC2 to SW1 f0/3, ... PC5 to SW1 f0/6", and the
  /// list form "DHCP1, DNS1, ... to SW1 FastEthernet0/7-0/12" pairs its six
  /// names with six ports in the order both were written.
  ///
  /// Without this the link regexes saw ONE device (the last name of the
  /// range) against ONE port (the first of the range), so a ten-PC and
  /// six-server request became two cables.
  static String expandCablingRanges(
    String text, {
    required List<NetNode> endpoints,
    required List<NetNode> switches,
    required String? Function(String) node,
  }) {
    final known = {for (final n in endpoints) n.name.toLowerCase()};
    final switchNames = {for (final n in switches) n.name.toLowerCase()};
    if (known.isEmpty || switchNames.isEmpty) return text;
    // The port range and its switch; the device list is the clause in front
    // of it, up to the previous sentence or range.
    final range = _rx72;
    var clauseFrom = 0;
    return text.replaceAllMapped(range, (m) {
      final sw = node(m.group(1)!);
      if (sw == null || !switchNames.contains(sw.toLowerCase())) {
        return m.group(0)!;
      }
      final head = text.substring(clauseFrom, m.start);
      final breaks = [
        head.lastIndexOf('.'),
        head.lastIndexOf(';'),
        head.lastIndexOf('\n'),
      ].reduce((a, b) => a > b ? a : b);
      final clause = head.substring(breaks + 1);
      final devices = deviceSpan(clause, known);
      // "f0/2-0/6" ends on slot 6; "f0/2-6" is the same range written short.
      final firstSlot = int.tryParse(m.group(4)!) ?? 0;
      final lastSlot = int.tryParse(m.group(6) ?? m.group(5)!) ?? 0;
      final portPrefix = '${m.group(2)!}${m.group(3)!}';
      final ports = <String>[];
      for (
        var slot = firstSlot;
        slot <= lastSlot && ports.length < devices.length;
        slot++
      ) {
        ports.add('$portPrefix/$slot');
      }
      if (ports.isEmpty) return m.group(0)!;
      clauseFrom = m.end;
      final pairs = devices.length < ports.length
          ? devices.length
          : ports.length;
      return [
        for (var i = 0; i < pairs; i++)
          '${node(devices[i]) ?? devices[i]} to $sw ${ports[i]}',
      ].join(', ');
    });
  }

  /// The shared secret the brief actually supplies, or null.
  ///
  /// A KEY WORD is only a key when a value follows it.  "using the same
  /// shared key on the server and router" says the two ends agree and never
  /// says what it is: reading the next word produced `tacacs-server key on`
  /// on the router and a client entry keyed "on" on the server.  Words that
  /// are never a secret are skipped instead, and the brief's own key wins.
  static final RegExp _keyValue = RegExp(
    r'\b(?:pre[- ]?shared|shared|psk|secret)?\s*keys?\s*'
    r'(?:is|are|=|:)?\s*([^\s,;.]+)',
    caseSensitive: false,
  );

  static const Set<String> keyStopWords = {
    'a',
    'an',
    'and',
    'are',
    'as',
    'at',
    'across',
    'b',
    'be',
    'between',
    'both',
    'by',
    'do',
    'does',
    'each',
    'for',
    'from',
    'i',
    'in',
    'is',
    'it',
    'its',
    'key',
    'keys',
    'must',
    'no',
    'not',
    'of',
    'on',
    'or',
    'same',
    'server',
    'shared',
    'should',
    'that',
    'the',
    'their',
    'they',
    'this',
    'to',
    'use',
    'used',
    'using',
    'value',
    'we',
    'will',
    'with',
    'you',
  };

  static String? readSharedKey(String text) {
    for (final m in _keyValue.allMatches(text)) {
      final value = m.group(1)!.replaceAll(_rx8, '');
      if (value.isEmpty || keyStopWords.contains(value.toLowerCase())) {
        continue;
      }
      return value;
    }
    return null;
  }

  /// The nouns people use for the login half of an account.
  ///
  /// A brief is not a schema: "client name", "client-name", "clinet name",
  /// "login", "account name", "userid" and the Arabic "اسم المستخدم" all mean
  /// the same thing. The list is ordered longest-first so "username" and
  /// "user name" win over the bare "user". Every variant is rewritten to the
  /// same short token before the pair is read, and the rewrite keeps the
  /// text's length, so a credential's offset still points at the words the
  /// user actually typed - which is how it is assigned to the right server.
  static const String _userLabel =
      r'(?:'
      r'اسم\s*المستخدم|اسم\s*الحساب|اسم\s*العميل|'
      r'باسم|الاسم|اسمه|اسم|'
      r'المستخدم|اليوزر|يوزر|الحساب|العميل|'
      r'client\s*[-\s_]?\s*name|clinet\s*[-\s_]?\s*name|'
      r'cli\s*[-\s_]?\s*name|'
      r'user\s*[-\s_]?\s*name|user\s*[-\s_]?\s*id|'
      r'login\s*[-\s_]?\s*name|account\s*[-\s_]?\s*name|'
      r'acct\s*[-\s_]?\s*name|client\s*[-\s_]?\s*id|'
      r'client|clinet|cli|user|login|account|acct'
      r')';

  /// The nouns people use for the password, including two-word spellings.
  static const String _passwordLabel =
      r'(?:'
      r'كلمة\s*المرور|كلمة\s*السر|كلمة\s*مرور|كلمة\s*سر|'
      r'الباسورد|باسوورد|باسورد|'
      r'password|pass\s*[-\s_]?\s*word|passcode|pass\s*code|'
      r'passwd|pwd|pass|secret'
      r')';

  /// Every phrase that introduces an account, in one pass.
  ///
  /// The contextual forms are here because people label the account with the
  /// server it lives on or with "with name": "AAA server with name ibrahim",
  /// "server named ibrahim", "whose name is ibrahim", "name: ibrahim". A bare
  /// "name" away from those phrases is not a login label.
  static final RegExp _credentialLabel = RegExp(
    '(?<user>(?<![A-Za-z0-9_])$_userLabel(?![A-Za-z0-9_]))|'
    '(?<passlabel>(?<![A-Za-z0-9_])$_passwordLabel(?![A-Za-z0-9_]))|'
    r'(?<server>\bservers?\b\s*[,;]?\s*(?:with\s+)?(?:the\s+)?'
    r'(?:named|name|called)\b)|'
    r'(?<withname>\bwith\s+(?:the\s+)?name\b)|'
    r'(?<whosename>\bwhose\s+name\s+is\b)|'
    r'(?<nameis>\b(?:the\s+)?name\s+is\b)|'
    r'(?<namepunct>\b(?:the\s+)?name\s*[:=])',
    caseSensitive: false,
  );

  /// Rewrite every label to the same short token without moving an offset.
  static String _canonicalCredentialText(String text) {
    if (text.isEmpty) return text;
    final out = StringBuffer();
    var index = 0;
    for (final quoted in _quotedCredentialValue.allMatches(text)) {
      out.write(_canonicalLabels(text.substring(index, quoted.start)));
      out.write(quoted.group(0)!);
      index = quoted.end;
    }
    out.write(_canonicalLabels(text.substring(index)));
    return out.toString();
  }

  /// A label word inside a quoted value belongs to the value: "password
  /// "Lab Pass 1"" must not canonicalize the "Pass" in the middle of it.
  static final RegExp _quotedCredentialValue = RegExp(
    r'''(?:"[^"\r\n]{1,128}"|'[^'\r\n]{1,128}')''',
  );

  static String _canonicalLabels(String text) => text.replaceAllMapped(
    _credentialLabel,
    (match) {
      final matched = match.group(0)!;
      // replaceAllMapped types its callback as Match, which has no named
      // groups; the pattern is a RegExp, so the value is always a RegExpMatch.
      final named = match as RegExpMatch;
      final isUser =
          named.namedGroup('user') != null ||
          named.namedGroup('server') != null ||
          named.namedGroup('withname') != null ||
          named.namedGroup('whosename') != null ||
          named.namedGroup('nameis') != null ||
          named.namedGroup('namepunct') != null;
      final token = isUser ? 'usr' : 'pwd';
      // The tokens are three characters and every label is at least that
      // long; keeping the length exact is what preserves [Credential.at].
      if (matched.length < token.length) return matched;
      return token.padRight(matched.length);
    },
  );

  /// One account value: a quoted phrase with spaces, or one unbroken word.
  static const String _credentialValue =
      r'''(?:"[^"\r\n]{1,128}"|'[^'\r\n]{1,128}'|[^\s,;:]{1,128})''';

  /// The same value, captured. [readCredentials] reads the pair by group
  /// number, so every value position has to be this and not the bare
  /// [_credentialValue]; a non-capturing group there throws a RangeError.
  static const String _credentialValueCapture = '($_credentialValue)';

  /// "username ibrahim with password LabPass1" and every label variant.
  static final RegExp credentialPattern = RegExp(
    r'\busr\b\s*(?:is|are|was|:|=|-|of)?\s*'
    '$_credentialValueCapture'
    r'\s*[,;]?\s*(?:(?:(?:with|and|its|their|is|of|plus)\s+)|(?:و\s*)){0,2}'
    r'(?:the\s+)?\bpwd\b\s*(?:is|are|was|:|=|-|of)?\s*'
    '$_credentialValueCapture',
    caseSensitive: false,
  );

  /// The pair written password-first: "password X for username ibrahim".
  static final RegExp credentialPatternReversed = RegExp(
    r'\bpwd\b\s*(?:is|are|was|:|=|-)?\s*'
    '$_credentialValueCapture'
    r'\s*[,;]?\s*(?:(?:(?:with|and|for|of|as|plus)\s+)|(?:و\s*)){0,2}'
    r'(?:the\s+)?\busr\b\s*(?:is|are|was|:|=|-|of)?\s*'
    '$_credentialValueCapture',
    caseSensitive: false,
  );

  /// "password for user ibrahim is X", where the password value comes last.
  static final RegExp _passwordForUser = RegExp(
    r'\bpwd\b\s+(?:for|of)\s+(?:the\s+)?\busr\b\s*'
    '$_credentialValueCapture'
    r'\s*(?:is|:|=)\s*'
    '$_credentialValueCapture',
    caseSensitive: false,
  );

  /// Arabic particles, in the spelling the bridge folds them to (أ/إ/آ -> ا,
  /// ى -> ي) plus the un-folded forms for the callers that read raw text.
  ///
  /// A brief that says "the router asks for the username and password" names
  /// the two concepts and states no account at all, so the word sitting
  /// between the two labels is a conjunction and never a value.
  static const Set<String> _arabicValueStopWords = {
    'و',
    'او',
    'أو',
    'ثم',
    'مع',
    'من',
    'الي',
    'إلى',
    'علي',
    'على',
    'عن',
    'في',
    'بل',
    'لكن',
    'ايضا',
    'أيضا',
    'كذلك',
    'هو',
    'هي',
    'هم',
    'ان',
    'أن',
    'إن',
    'كان',
    'ما',
    'لا',
    'كل',
    'هذا',
    'هذه',
    'ذلك',
    'الذي',
    'التي',
    'عند',
    'بعد',
    'قبل',
    'ام',
    'أم',
    'لها',
    'له',
    'بها',
    'به',
  };

  /// Values that are labels or prose, never the account itself.
  static const Set<String> _credentialValueStopWords = {
    ...secretStopWords,
    ..._arabicValueStopWords,
    'plus',
    'name',
    'named',
    'username',
    'user',
    'userid',
    'login',
    'account',
    'acct',
    'client',
    'clinet',
    'cli',
    'password',
    'pass',
    'pwd',
    'passwd',
    'secret',
    'credential',
    'credentials',
    'something',
    'whatever',
    'nothing',
    'placeholder',
    'redacted',
    '[redacted]',
    '<redacted>',
    'none',
    'null',
    'empty',
    'unchanged',
    'required',
    'mandatory',
    'needed',
    'stored',
    'hashed',
    'encrypted',
    'strong',
    'weak',
    'complex',
    'unknown',
    'missing',
    'supplied',
    'provided',
    'configured',
    'changed',
    'reset',
    'default',
    'case',
    'sensitive',
  };

  /// Every login the brief states, in the order it says them.
  ///
  /// All three shapes are scanned, so order does not matter: user first,
  /// password first, and "password for user X is Y". A value that is only a
  /// label, a connective, or a placeholder is skipped on the same
  /// [secretStopWords] rule the rest of the parser uses.
  static List<Credential> readCredentials(String text) {
    final found = <Credential>[];
    final canonical = _canonicalCredentialText(text);

    String clean(String value) {
      var out = value.trim();
      if (out.length >= 2 &&
          ((out.startsWith('"') && out.endsWith('"')) ||
              (out.startsWith("'") && out.endsWith("'")))) {
        out = out.substring(1, out.length - 1).trim();
      }
      return out.replaceAll(_rx73, '');
    }

    void take(String user, String pass, int at, String whole) {
      final u = clean(user);
      final p = clean(pass);
      if (u.isEmpty || p.isEmpty) return;
      if (!_rx74.hasMatch(u)) return;
      if (_credentialValueStopWords.contains(u.toLowerCase())) return;
      if (_credentialValueStopWords.contains(p.toLowerCase())) return;
      if (found.any((c) => c.username.toLowerCase() == u.toLowerCase())) {
        return;
      }
      found.add(Credential(u, p, at, whole));
    }

    String source(int start, int end) =>
        start >= 0 && end <= text.length && start <= end
        ? text.substring(start, end)
        : canonical.substring(start, end);

    for (final m in credentialPattern.allMatches(canonical)) {
      take(m.group(1)!, m.group(2)!, m.start, source(m.start, m.end));
    }
    for (final m in credentialPatternReversed.allMatches(canonical)) {
      take(m.group(2)!, m.group(1)!, m.start, source(m.start, m.end));
    }
    for (final m in _passwordForUser.allMatches(canonical)) {
      take(m.group(1)!, m.group(2)!, m.start, source(m.start, m.end));
    }
    found.sort((a, b) => a.at.compareTo(b.at));
    return found;
  }

  /// A "KEY WORD value" phrase with the keyword captured, so the caller can
  /// tell whose secret it is.  `pre-shared key X` and `psk X` belong to the
  /// VPN; a bare `key X` in the same brief is the AAA or routing one.
  static final RegExp _keyPhrase = RegExp(
    r'\b(pre[- ]?shared|shared|psk)?\s*keys?\s*(?:is|are|=|:)?\s*([^\s,;.]+)',
    caseSensitive: false,
  );

  /// The shared key to write on BOTH ends, or null when the brief leaves it
  /// unsaid.
  ///
  /// A brief that names a key but gives no value - "using the same shared key
  /// on the server and router" - has left it unsaid, and the app must not fill
  /// that silence in from the account password: the two are different secrets
  /// and the adapters' documented lab default stands.  A brief that never
  /// mentions a key at all is the ordinary single-secret lab case, where the
  /// account password IS the secret the router and the server share.
  ///
  /// A PRE-SHARED key belongs to the VPN, so it is skipped here: one brief
  /// naming both an IPsec PSK and a TACACS+ account was handing the VPN's
  /// secret to the AAA server, and the two ends then disagreed. An explicitly
  /// stated AAA key keeps this parser's long-standing lower-casing, which the
  /// router and server renderings both read from this one field and so stay
  /// identical; the account fallback keeps the case the user typed.
  static String? resolveAaaKey(String text, Credential? account) {
    var mentionsAaaKey = false;
    for (final m in _keyPhrase.allMatches(text)) {
      final keyword = (m.group(1) ?? '').toLowerCase();
      if (keyword.startsWith('pre') || keyword == 'psk') continue;
      mentionsAaaKey = true;
      final value = m.group(2)!.replaceAll(_rx75, '');
      if (value.isEmpty || keyStopWords.contains(value.toLowerCase())) {
        continue;
      }
      return value.toLowerCase();
    }
    if (account == null || mentionsAaaKey) return null;
    return account.password.isEmpty ? null : account.password;
  }

  /// A time-of-day range, ignoring anything that is part of an address.
  ///
  /// The connector between the two numbers is the same character a network
  /// uses to join a range ("192.168.10.100-192.168.10.200"), so a bare digit
  /// pattern reads a subnet pool as office hours. A candidate is dropped when
  /// either end continues into a NUMBER - a digit, or a dot that has a digit
  /// on its far side. A sentence-ending period is not part of a number, so
  /// "business hours 09:00 to 17:00." still reads as a time; and because the
  /// trailing period always follows the match's own last digit, only the
  /// FAR side of it can say whether an address continues.
  static RegExpMatch? _timeRange(String text) {
    final pattern = _rx76;
    final digit = _rx77;
    String? at(int index) =>
        index < 0 || index >= text.length ? null : text[index];

    for (final m in pattern.allMatches(text)) {
      // Left of the match: a digit, or a dot whose own left side is a digit.
      final b = at(m.start - 1);
      if (b != null && digit.hasMatch(b)) continue;
      if (b == '.' && digit.hasMatch(at(m.start - 2) ?? '')) continue;
      // Right of the match: a digit, or a dot whose own right side is a digit.
      final a = at(m.end);
      if (a != null && digit.hasMatch(a)) continue;
      if (a == '.' && digit.hasMatch(at(m.end + 1) ?? '')) continue;
      return m;
    }
    return null;
  }

  /// What stands in for a value that was redacted.
  static const redacted = '[redacted]';

  /// Words that follow a secret keyword without being one: "the password
  /// policy", "the enable secret must differ", "the same key on both ends".
  /// [keyStopWords] is the list this parser already uses to tell a key value
  /// from the next ordinary word; these are the same decision for a brief that
  /// talks about a password instead of supplying one.
  static const Set<String> secretStopWords = {
    ...keyStopWords,
    'policy',
    'policies',
    'differ',
    'differs',
    'different',
    'per',
  };

  /// A password-like value in free text: `password X`, `secret X`,
  /// `shared key X` / `pre-shared key X`, `psk X`, and `enable secret X` (the
  /// plain `secret` covers the last one).  A quoted value is taken whole, so
  /// `password "S3cret!"` is replaced as one thing, and the trailing
  /// punctuation of a brief ("password x.") is left outside the match.
  ///
  /// A bare `key` IS matched, because "key is cisco123" is a credential and the
  /// next word decides which of the two readings it is (see
  /// [secretStopWords]).  A bare `pass` is NOT: in a sentence "a pass route
  /// through the top" is English, and there the word after it says so.
  ///
  /// Group 1 is the keyword, group 2 the separator the user wrote and group 3
  /// the value, so the redaction keeps the brief's own punctuation.
  static final RegExp _secretValue = RegExp(
    r"""\b((?:pre[ -]?shared|shared)?[ -]?key|psk|password|passwd|secret)\b(?![\w-])"""
    r"""([ \t]*(?:(?:is|are|of)\b[ \t]*)?[:=][ \t]*|[ \t]+(?:(?:is|are|of)\b[ \t]+)?)"""
    r"""("[^"\r\n]+"|'[^'\r\n]+'|[^\s,;]+)""",
    caseSensitive: false,
  );

  // IOS encryption/type numbers are syntax, not the secret. Keep those and
  // command arguments (peer addresses, privilege levels, etc.) intact. Never
  // allow whitespace in a prefix or value to cross a configuration line.
  static final RegExp _cliSecretValue = RegExp(
    r'^(\s*(?:'
    r'enable[ \t]+(?:secret|password)(?:[ \t]+level[ \t]+\d+)?|'
    r'username[ \t]+\S+(?:[ \t]+privilege[ \t]+\d+)?[ \t]+(?:secret|password)|'
    r'password|(?:tacacs|radius)-server(?:[ \t]+host[ \t]+\S+)?[ \t]+key|'
    r'crypto[ \t]+isakmp[ \t]+key|pre-shared-key(?:[ \t]+(?:local|remote))?|'
    r'key-string|neighbor[ \t]+\S+[ \t]+password|'
    r'ip[ \t]+ospf[ \t]+(?:authentication-key|message-digest-key[ \t]+\d+[ \t]+md5)'
    r')(?:[ \t]+[05789])?[ \t]+)'
    r'''("[^"\r\n]*"|'[^'\r\n]*'|[^\s]+)''',
    caseSensitive: false,
  );
  static final RegExp _cliCommunity = RegExp(
    r'^(\s*snmp-server[ \t]+community[ \t]+)([^\s]+)',
    caseSensitive: false,
  );

  /// [text] with every password-like value replaced by [redacted].
  ///
  /// The plan notes quote the user's own brief back ("parsed offline from:
  /// ..."), and a brief is where people type credentials.  The notes are
  /// persisted, exported and shown next to the plan, so a password written
  /// there would sit in clear text in the database and in every export - which
  /// is exactly what `includeSecrets: false` promises not to do.  Redacting
  /// where the note is written keeps the stored value safe as well as the
  /// exported one; the credential itself still reaches the executor through
  /// [SecurityIntent], which is where it belongs.
  static String redactSecrets(String text) {
    // Serialized configurations must be decoded first: JSON's escaped newline
    // is not a CLI line boundary, and rewriting the serialized bytes can eat
    // the rest of a device config (or invalidate its enclosing document).
    final trimmed = text.trimLeft();
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      try {
        dynamic redactValue(dynamic value) {
          if (value is String) return redactSecrets(value);
          if (value is List) return value.map(redactValue).toList();
          if (value is Map) {
            return value.map((key, value) => MapEntry(key, redactValue(value)));
          }
          return value;
        }

        final decoded = jsonDecode(text);
        final safe = redactValue(decoded);
        return jsonEncode(safe) == jsonEncode(decoded)
            ? text
            : jsonEncode(safe);
      } catch (_) {
        // Not JSON: it is still free text, redacted one physical line at a time.
      }
    }
    return text.replaceAllMapped(_rx78, (lineMatch) {
      final line = lineMatch.group(0)!;
      for (final command in [_cliSecretValue, _cliCommunity]) {
        final match = command.firstMatch(line);
        if (match != null) {
          return line.replaceRange(
            match.start,
            match.end,
            '${match.group(1)}$redacted',
          );
        }
      }
      // These commands manage encryption/keys; they contain no credential.
      if (_rx79.hasMatch(line)) {
        return line;
      }
      return line.replaceAllMapped(_secretValue, (m) {
        final value = m.group(3)!;
        final bare = value.replaceAll(_rx80, '').replaceAll(_rx81, '');
        // Redaction must be idempotent: a span's excerpt is redacted when it
        // is built and again when it is serialised, and a second pass must
        // not change [redacted] into [redacted]] or similar.
        if (bare == NetworkIntent.redacted) return m.group(0)!;
        if (bare.isEmpty || secretStopWords.contains(bare.toLowerCase())) {
          return m.group(0)!;
        }
        final tail = _trailingPunctuation(value);
        return '${m.group(1)}${m.group(2)}$redacted$tail';
      });
    });
  }

  /// The ";" and "." a brief puts after a value, which belong to the sentence
  /// rather than to the secret.
  static String _trailingPunctuation(String value) =>
      // A value inside a sentence often ends in a closing bracket as well as
      // punctuation ("added account admin (password cisco123)"). Keeping the
      // bracket is what stops a redacted export from reading as broken prose.
      _rx82.firstMatch(value)?.group(0) ?? '';

  /// Put back the secrets a redacted copy of [plan] dropped, using the app's
  /// own record of what the user said - [transcript].
  ///
  /// A plan written with `includeSecrets: false` has every `password`/`secret`
  /// key removed, which leaves an account row that still names its user but no
  /// longer holds the password. Restoring that shape and then validating it
  /// reported "an account missing username or password" for a credential the
  /// user HAD supplied, and the build stayed withheld for good: the plan could
  /// not be repaired, because inventing a password is exactly what the app
  /// must never do. The transcript is the other half of the same record, so the
  /// value is recovered from there instead: every value put back here is one
  /// the user typed.
  ///
  /// Only empty slots are filled, so a plan that genuinely has no credential
  /// still reports the gap and still asks the user for it.
  static NetworkIntent recoverRedactedSecrets(
    NetworkIntent plan,
    String transcript,
  ) {
    final text = transcript.trim();
    if (text.isEmpty) return plan;
    final passwords = <String, String>{
      for (final c in readCredentials(text))
        if (c.password.isNotEmpty) c.username.toLowerCase(): c.password,
    };
    final enableSecret = _rx11.firstMatch(text)?.group(1);
    if (passwords.isEmpty && enableSecret == null) return plan;

    // --- the account rows the plan itself carries --------------------------
    var nodesChanged = false;
    final nodes = <NetNode>[];
    for (final node in plan.nodes) {
      Map<String, dynamic>? rebuilt;
      for (final entry in node.serviceRules.entries) {
        final raw = entry.value;
        if (raw is! Map) continue;
        final users = raw['users'];
        if (users is! List) continue;
        List<dynamic>? filled;
        for (var i = 0; i < users.length; i++) {
          final item = users[i];
          if (item is! Map) continue;
          final row = Map<String, dynamic>.from(item);
          final name = (row['username'] ?? '').toString().trim();
          if (name.isEmpty) continue;
          if ((row['password'] ?? '').toString().trim().isNotEmpty) continue;
          final found = passwords[name.toLowerCase()];
          if (found == null) continue;
          row['password'] = found;
          (filled ??= List<dynamic>.from(users))[i] = row;
        }
        if (filled != null) {
          rebuilt ??= Map<String, dynamic>.from(node.serviceRules);
          rebuilt[entry.key] = {
            ...Map<String, dynamic>.from(raw),
            'users': filled,
          };
        }
      }
      if (rebuilt == null) {
        nodes.add(node);
        continue;
      }
      nodesChanged = true;
      nodes.add(
        NetNode(
          name: node.name,
          type: node.type,
          model: node.model,
          exactModel: node.exactModel,
          modules: node.modules,
          variantKey: node.variantKey,
          mgmtIp: node.mgmtIp,
          siteId: node.siteId,
          services: node.services,
          serviceRules: rebuilt,
        ),
      );
    }

    // --- the security fields ------------------------------------------------
    var security = plan.security;
    if (security.requested) {
      final rows = nodes
          .where((n) => n.name == security.aaaServer)
          .expand(
            (n) =>
                (n.serviceRules['aaa'] as Map?)?['users'] as List? ??
                const <dynamic>[],
          );
      String? accountUser = security.aaaUsername;
      String? accountPass = security.aaaAccountPassword;
      for (final row in rows) {
        if (row is! Map) continue;
        final name = (row['username'] ?? '').toString().trim();
        final pass = (row['password'] ?? '').toString().trim();
        if (name.isEmpty) continue;
        if ((accountUser ?? '').isEmpty) accountUser = name;
        if ((accountPass ?? '').isEmpty && pass.isNotEmpty) accountPass = pass;
      }
      if ((accountPass ?? '').isEmpty && (accountUser ?? '').isNotEmpty) {
        accountPass = passwords[accountUser!.toLowerCase()];
      }
      final account = (accountUser ?? '').isEmpty || (accountPass ?? '').isEmpty
          ? null
          : Credential(accountUser!, accountPass!, 0, 'aaa $accountUser');
      final secJson = security.toJson(includeSecrets: true);
      var secTouched = false;
      void fill(String key, String? value) {
        final current = (secJson[key] ?? '').toString().trim();
        if (current.isNotEmpty || (value ?? '').isEmpty) return;
        secJson[key] = value!;
        secTouched = true;
      }

      fill('aaaUsername', accountUser);
      fill('aaaAccountPassword', accountPass);
      fill('aaaPassword', resolveAaaKey(text, account));
      fill('enableSecret', enableSecret);
      fill('vpnPreSharedKey', _preSharedKeyIn(text));
      if (secTouched) security = SecurityIntent.fromJson(secJson);
    }

    if (!nodesChanged && security == plan.security) return plan;
    return plan.copyWith(nodes: nodes, security: security);
  }

  /// A PRE-SHARED key the brief states ("pre-shared key LabKey1", "psk X"),
  /// skipped when the brief only talks about a key and supplies none.
  static String? _preSharedKeyIn(String text) {
    for (final m in _keyPhrase.allMatches(text)) {
      final keyword = (m.group(1) ?? '').toLowerCase();
      if (!keyword.startsWith('pre') && keyword != 'psk') continue;
      final value = m.group(2)!.replaceAll(_rx75, '');
      if (value.isEmpty || keyStopWords.contains(value.toLowerCase())) continue;
      return value;
    }
    return null;
  }

  /// Prefix length for a dotted mask ("255.255.255.0" -> 24), or 24
  /// when the mask is not a clean prefix mask.
  static int _prefixLengthForMask(String mask) {
    final parts = mask.split('.').map(int.tryParse).toList();
    if (parts.length != 4 || parts.any((p) => p == null)) return 24;
    final value =
        (parts[0]! << 24) | (parts[1]! << 16) | (parts[2]! << 8) | parts[3]!;
    final inverted = (~value) & 0xFFFFFFFF;
    if (inverted & (inverted + 1) != 0) return 24;
    return 32 - inverted.bitLength;
  }

  /// Dotted mask for a prefix length ("24" -> "255.255.255.0").
  static String prefixToMask(String prefix) {
    final bits = int.tryParse(prefix) ?? 24;
    final clamped = bits.clamp(0, 32);
    final mask = clamped == 0 ? 0 : (0xFFFFFFFF << (32 - clamped)) & 0xFFFFFFFF;
    return [
      (mask >> 24) & 255,
      (mask >> 16) & 255,
      (mask >> 8) & 255,
      mask & 255,
    ].join('.');
  }

  /// True when [ip] sits inside the subnet [network]/[prefix].
  static bool sameNetwork(String ip, String network, int prefix) {
    final a = ip.trim().split('.');
    final b = network.trim().split('.');
    if (a.length != 4 || b.length != 4) return false;
    if (prefix < 0 || prefix > 32) return false;
    var value = 0, base = 0;
    for (var i = 0; i < 4; i++) {
      final x = int.tryParse(a[i]);
      final y = int.tryParse(b[i]);
      if (x == null || y == null || x < 0 || x > 255 || y < 0 || y > 255) {
        return false;
      }
      value = (value << 8) | x;
      base = (base << 8) | y;
    }
    final width = prefix;
    final mask = width == 0 ? 0 : (0xFFFFFFFF << (32 - width)) & 0xFFFFFFFF;
    return (value & mask) == (base & mask);
  }

  /// Which VLAN the wording pinned each device kind to: "pcs in vlan 10",
  /// "vlan 20 for the guest access points". Keys are [DeviceKind.type]
  /// values ('pc', 'server', 'wireless', ...); a kind the wording did not
  /// pin is absent and keeps the round-robin spread the planner has always
  /// used.
  static Map<String, int> _vlanRolesFrom(String lower) {
    final roles = <String, int>{};

    // Words that carry no device meaning inside a pinned-VLAN phrase:
    // "the guest ACCESS POINTS" names the same kind as "access points".
    const filler = {
      'the',
      'a',
      'an',
      'our',
      'their',
      'all',
      'guest',
      'staff',
      'wired',
      'fixed',
      'for',
      'in',
      'on',
      'to',
      'of',
      'and',
      'or',
      'with',
      'devices',
      'device',
      'kind',
      'ones',
    };
    String single(String w) =>
        w.length > 2 && w.endsWith('s') && !w.endsWith('ss')
        ? w.substring(0, w.length - 1)
        : w;

    // The longest device-kind phrase inside [phrase], if any: n-grams are
    // tried longest first, so "access points" beats a stray inner word.
    String? kindIn(String phrase) {
      final words = phrase
          .toLowerCase()
          .split(_rx83)
          .where((w) => w.isNotEmpty && !filler.contains(w))
          .toList();
      for (var start = 0; start < words.length; start++) {
        for (var end = words.length; end > start; end--) {
          final wordsIn = words.sublist(start, end);
          final kind =
              deviceKindFor(wordsIn.join(' ')) ??
              deviceKindFor(wordsIn.map(single).join(' '));
          if (kind != null) return kind.type;
        }
      }
      if (_rx84.hasMatch(phrase)) {
        return 'pc';
      }
      return null;
    }

    bool valid(int v) => v > 0 && v <= 4094;
    // "pcs in vlan 10", "servers in vlan 10", "access points in vlan 20".
    for (final m in _rx85.allMatches(lower)) {
      final v = int.parse(m.group(2)!);
      if (!valid(v)) continue;
      final kind = kindIn(m.group(1)!);
      if (kind != null) roles[kind] = v;
    }
    // "vlan 20 for the guest access points" - the phrase runs to the next
    // clause boundary.
    for (final m in _rx86.allMatches(lower)) {
      final v = int.parse(m.group(1)!);
      if (!valid(v)) continue;
      final kind = kindIn(m.group(2)!);
      if (kind != null) roles[kind] = v;
    }
    return roles;
  }

  /// Very small heuristic parser so the app works offline without Gemini.
  /// Handles: "2 routers 1 switch", "192.168.1.0/24", "ospf", vlan numbers,
  /// explicit models ("use 4331") or best-fit router choice - and, through
  /// [bridgeBrief], the same request written in Arabic, with Arabic-Indic
  /// digits, with a dotted mask or with the numbers spelled out.
  /// How many people the brief says the network is for - "a corporate network
  /// for 40 users" is 40 - or null when it names no headcount.
  ///
  /// Deliberately narrow: a number immediately followed by a head word. This
  /// is the figure the design has to SUPPORT, not the device list ("15 PCs"),
  /// which is what the plan is actually built from. A subnet question ("how
  /// many hosts does a /28 hold"), a credential ("password 123") and a server
  /// role ("1 DHCP server") are none of them a headcount.
  static int? statedUserCount(String text) {
    final match = _rx87.firstMatch(text);
    final value = int.tryParse(match?.group(1) ?? '');
    if (value == null || value <= 0 || value > 5000) return null;
    return value;
  }

  /// How many desks a plan actually seats: PCs and laptops, the two kinds a
  /// person sits at. Phones, tablets and printers are not seats.
  static int deskSeats(List<NetNode> nodes) =>
      nodes.where((n) => n.type == 'pc' || n.type == 'laptop').length;

  /// The popup a self-contradicting brief earns - "for 40 users ... 15 PCs ...
  /// 10 PCs" - or null when there is nothing to ask.
  ///
  /// The plan keeps the devices the brief listed; the question is whether the
  /// headcount it also stated should grow them. The answer travels as a normal
  /// follow-up message ([PlanPromptOption.reply]), so "add 15 more PCs" is
  /// planned by the same code path a typed request uses.
  static final _explicitSharedSeats = RegExp(
    r'\b(?:use|share|sharing)\s+(?:the\s+same\s+)?\d+\s+'
    r'(?:wired\s+)?(?:pcs?|computers?|workstations?|desktops?)\b',
    caseSensitive: false,
  );

  static PlanPrompt? headcountPrompt({
    required String brief,
    required List<NetNode> nodes,
  }) {
    final stated = statedUserCount(brief);
    if (stated == null) return null;
    if (RegExp(r'\bshifts?\b', caseSensitive: false).hasMatch(brief) &&
        _explicitSharedSeats.hasMatch(brief)) {
      return null;
    }
    final seats = deskSeats(nodes);
    if (seats == 0 || seats == stated) return null;
    final missing = (stated - seats).abs();
    final grow = stated > seats;
    final plural = seats == 1 ? 'PC' : 'PCs';
    return PlanPrompt(
      id: 'headcount:$stated:$seats',
      title: 'Heads up: $stated users, $seats $plural',
      message: grow
          ? 'Your brief is for $stated users, but its device list names $seats '
                '$plural. Nothing was invented: the plan has the $seats you '
                'listed, and the LANs and DHCP scope are sized for $stated.\n\n'
                'Add the missing $missing?'
          : 'Your brief is for $stated users, but its device list names $seats '
                '$plural. The plan has the $seats you listed.\n\n'
                'Keep them, or say "make it $stated PCs" and I will trim it.',
      options: [
        if (grow)
          PlanPromptOption(
            label: 'Add $missing $plural (make it $stated)',
            reply: 'add $missing more PCs',
            recommended: true,
          ),
        PlanPromptOption(
          label: 'Keep the $seats $plural I listed',
          recommended: !grow,
        ),
      ],
    );
  }

  /// Record a headcount disagreement on the plan itself: the popup the user
  /// answers, and one assumption in the plan's own words - so the answer and
  /// the built file can never tell two different stories about the count.
  static NetworkIntent _withHeadcountCheck(String brief, NetworkIntent intent) {
    final prompt = headcountPrompt(brief: brief, nodes: intent.nodes);
    if (prompt == null) return intent;
    return intent.copyWith(
      prompts: [...intent.prompts, prompt],
      assumptions: [
        ...intent.assumptions,
        'The brief asks for ${statedUserCount(brief)} users but names '
            '${deskSeats(intent.nodes)} PCs: the plan builds the PCs it was '
            'given, and the subnets and DHCP scope are sized for the headcount.',
      ],
    );
  }

  // Thin delegates to the extracted reader. Every caller in the app says
  // `NetworkIntent.bridgeBrief(...)`; Dart has no way to re-export a static
  // member, so these one-liners are what keep the extraction invisible. They
  // are the second half of the seam: the behaviour is in parser.dart.
  static String bridgeBrief(String raw) => brief_reader.bridgeBrief(raw);
  static NormalizedMessage bridgeBriefWithMapping(String raw) =>
      brief_reader.bridgeBriefWithMapping(raw);
  static int? siteCount(String text) => brief_reader.siteCount(text);
  static Map<String, int>? perSiteCounts(String text) =>
      brief_reader.perSiteCounts(text);
  static bool namesAnyDeviceIn(String lower) =>
      brief_reader.namesAnyDeviceIn(lower);

  /// The brief reader lives in services/nlu/parser.dart. This stays as the
  /// name every caller already uses, so the extraction moved code without
  /// moving a single call site.
  static NetworkIntent parseSimple(String projectName, String rawText) =>
      brief_reader.parseBrief(projectName, rawText);

  static Future<NetworkIntent> parseSimpleAsync(
    String projectName,
    String rawText,
  ) => brief_reader.parseBriefAsync(projectName, rawText);

  /// Sizing pass + parse over an already-bridged brief. The phrasing index
  /// is consulted once, at the top of [parseSimple] - never here - so a
  /// replayed rewrite cannot replay itself.
  static NetworkIntent parseBridged(
    String projectName,
    String bridged,
    String rawText, [
    String? routerModelHint,
    String? switchModelHint,
  ]) {
    final lower = bridged.toLowerCase();
    // The sizing pack answers business briefs - "10 employees and two floors"
    // - before the parser proper runs. It is skipped for the two-site
    // security profile, which is its own deterministic lab, and for any brief
    // that states device counts: those are read exactly as written.
    //
    // The count exclusion used to exist only in the comment. Without it a
    // brief that already named its 25 PCs and 4 servers was still EXPANDED by
    // the sizing pack before parsing, and the expansion is a different
    // sentence: the role words and the credential moved apart, so "set up AAA
    // with the client name admin and password 123" was read as an account for
    // a server that no longer ran AAA.
    final statesCounts = _rx3.hasMatch(lower);
    final sized = (_looksLikeSecurityBranchLab(lower) || statesCounts)
        ? null
        : SizingService.forBrief(bridged);
    if (sized == null) {
      return _withHeadcountCheck(
        bridged,
        _parseBridgedBrief(
          projectName,
          bridged,
          rawText,
          routerModelHint,
          switchModelHint,
        ),
      );
    }
    final intent = _parseBridgedBrief(
      projectName,
      sized.expandedBrief,
      rawText,
      routerModelHint,
      switchModelHint,
    );
    return _withHeadcountCheck(
      bridged,
      intent.copyWith(
        // The sizing reasons read first, then its assumptions, then whatever
        // the parser itself assumed: the user reads them in that order.
        assumptions: [
          ...sized.reasons,
          ...sized.assumptions,
          ...intent.assumptions,
        ],
        questions: [...sized.questions, ...intent.questions],
        confidence: sized.confidence,
      ),
    );
  }

  /// The parser itself, over an already-bridged brief.
  /// The server a role word names when the name comes AFTER it.
  ///
  /// "DHCP on SRV1", "DNS is SRV2", "SRV3: http" bind one clause each.
  /// Only an explicit short connector counts, so prose such as "2 servers
  /// run DHCP and SRV2 hosts DNS" cannot hand SRV2 the first role.
  static String? _ownerAfterRole(
    String fragment,
    int wordEnd,
    Map<int, String> nameAt,
  ) {
    String? best;
    var bestGap = 1 << 30;
    for (final entry in nameAt.entries) {
      final at = entry.key;
      if (at < wordEnd) continue;
      final gap = at - wordEnd;
      if (gap > 24) continue;
      final between = fragment.substring(wordEnd, at).trim().toLowerCase();
      if (!_rx88.hasMatch(between)) {
        continue;
      }
      if (gap < bestGap) {
        bestGap = gap;
        best = entry.value;
      }
    }
    return best;
  }

  static final _explicitInventoryBudgetCount = RegExp(
    r'(?:\b(\d+)\s+(?:(?:more|extra|additional|end)\s+)?(?:routers?|switch(?:es)?|pcs?|servers?|laptops?|workstations?|computers?|devices?|printers?|firewalls?|hosts|access points?|aps?)\b|\b(?:routers?|switch(?:es)?|pcs?|servers?|laptops?|workstations?|computers?|devices?|printers?|firewalls?|hosts|access points?|aps?)\s*[:=]\s*(\d+)\b)',
  );

  static NetworkIntent _parseBridgedBrief(
    String projectName,
    String text,
    String rawText, [
    String? routerModelHint,
    String? switchModelHint,
  ]) {
    final lower = text.toLowerCase();
    if (_looksLikeSecurityBranchLab(lower)) {
      return _parseSecurityBranchLab(projectName, text);
    }
    final nodes = <NetNode>[];
    final vlans = <int>[];
    var routing = 'static';

    // Device counts are ONE pipeline's job: BriefSlotPipeline owns the
    // extraction rules (quantities, bare mentions, roles, per-site, labels,
    // the tiny-office default) and this parser consumes its map, so two
    // readers of the same brief can never drift apart. The facts still
    // needed by hand below - site counts, named servers, per-kind label
    // raises - are recomputed here exactly as before.
    NetworkIntent heldForBudget(String counts) {
      final explain =
          'Requested inventory: $counts. This request exceeds the local working-data budget; no topology was created or reduced. Split the design into independently planned groups.';
      return NetworkIntent(
        projectName: projectName,
        notes: [explain],
        assumptions: [explain],
        questions: ['Which group should be planned first?'],
        planningSource: 'working-data-budget',
        confidence: 0,
      );
    }

    // Guard exact explicit quantities before any site multiplication or
    // device allocation. Keep the original number rather than truncating it.
    for (final match in _explicitInventoryBudgetCount.allMatches(lower)) {
      final number = match.group(1) ?? match.group(2)!;
      final significant = number.replaceFirst(RegExp(r'^0+'), '');
      if (significant.length >
              PlanWorkingDataBudget.maxBytes.toString().length ||
          !PlanWorkingDataBudget.fits(
            BigInt.parse(significant.isEmpty ? '0' : significant),
          )) {
        return heldForBudget(match.group(0)!);
      }
    }
    final slots = BriefSlotPipeline.extractCounts(lower, text);
    final projected = slots.values.fold<BigInt>(
      BigInt.zero,
      (sum, count) => sum + BigInt.from(count),
    );
    if (!PlanWorkingDataBudget.fits(projected)) {
      return heldForBudget(
        slots.entries.map((e) => '${e.value} ${e.key}').join(', '),
      );
    }
    final routerCount = slots['router'] ?? 0;
    final switchCount = slots['switch'] ?? 0;
    final pcCount = slots['pc'] ?? 0;
    final serverCount = slots['server'] ?? 0;
    final kindCounts = <String, int>{
      for (final e in slots.entries)
        if (!const ['router', 'switch', 'pc', 'server'].contains(e.key))
          e.key: e.value,
    };
    // The site facts still reach the built intent below (a multi-site plan
    // carries them); per-site multiplication itself happened in the
    // pipeline.
    final sites = siteCount(text);
    final perSite = sites == null ? null : perSiteCounts(text);
    // How many routers each named site asked for, in site order ("Site A ...
    // 2 routers ... Site B ... 1 router" reads as [2, 1]). The addressing step
    // uses it to place a subnet the brief tied to a site on the LAN that site
    // owns.
    final siteRouters = BriefSlotPipeline.siteRouterCounts(text);
    // Servers the brief names one by one keep their names, so the label
    // list is needed by the node loop below.
    final namedServers = namedServerLabels(text);

    // What the brief actually stated, for the confidence below: a plan is
    // only as trustworthy as the details it was built from.
    final statedRouting = resolveRouting(lower) != null;
    final statedAddresses = _rx89.hasMatch(text);
    final statedCounts = deviceKinds.any(
      (kind) => RegExp(
        '(\\d{1,3})\\s*(?:${kind.keywords.map(RegExp.escape).join('|')})'
        '(?:es|s)?\\b',
      ).hasMatch(lower),
    );
    // The small-office fallback fired and the brief named no devices at
    // all: the plan is a guess, and the assumption and question below say
    // so instead of dressing it as a normal parse.
    final defaulted =
        routerCount == 1 &&
        switchCount == 1 &&
        pcCount == 0 &&
        serverCount == 0 &&
        !namesAnyDeviceIn(lower);
    final localConfidence = _localConfidence(
      statedCounts: statedCounts,
      statedRouting: statedRouting,
      statedAddresses: statedAddresses,
      defaulted: defaulted,
    );

    // Explicit labels are authoritative when the user names devices rather
    // than stating a quantity, e.g. "R1 and R2 ... Cisco 2911 routers".
    // The four kinds are raised inside the pipeline; every OTHER kind is
    // raised here, next to the nodes it creates.
    int highestLabel(String pattern) => RegExp(pattern)
        .allMatches(text)
        .map((m) => int.tryParse(m.group(1) ?? '') ?? 0)
        .fold(0, (max, value) => value > max ? value : max);

    // The hardware clause was stripped from the planner text, so the model
    // pick here cannot see "(2911)" - the reader passes what the brief named
    // as the hint, and the layout plans interfaces against THAT model's
    // real port count.
    final routerModel = (routerModelHint?.trim().isNotEmpty ?? false)
        ? routerModelHint!.trim()
        : bestRouterModel(lower);
    final switchModel = (switchModelHint?.trim().isNotEmpty ?? false)
        ? switchModelHint!.trim()
        : bestSwitchModel(lower);
    for (var i = 1; i <= routerCount; i++) {
      nodes.add(NetNode(name: 'R$i', type: 'router', model: routerModel));
    }
    for (var i = 1; i <= switchCount; i++) {
      nodes.add(NetNode(name: 'SW$i', type: 'switch', model: switchModel));
    }
    for (var i = 1; i <= pcCount; i++) {
      nodes.add(NetNode(name: 'PC$i', type: 'pc', model: 'PC-PT'));
    }
    // The named servers keep their names, in the order the brief listed them;
    // anything beyond them is numbered as before, skipping a name already
    // taken so two servers can never collide.
    for (var i = 1; i <= serverCount; i++) {
      var name = i <= namedServers.length ? namedServers[i - 1] : 'SRV$i';
      var bump = 1;
      while (nodes.any((n) => n.name == name)) {
        name = 'SRV$i${++bump}';
      }
      nodes.add(NetNode(name: name, type: 'server', model: 'Server-PT'));
    }
    for (final entry in kindCounts.entries) {
      if (entry.value <= 0) continue;
      final kind = deviceKindOf(entry.key)!;
      final prefix = devicePrefix(kind.type);
      // "2 IP phones" next to an explicit 'PH1' must not create PH1, PH2 and
      // PH3: the highest label the brief already used is subtracted first.
      final labelled = highestLabel('\\b$prefix(\\d+)\\b');
      final total = entry.value > labelled ? entry.value : labelled;
      for (var i = 1; i <= total; i++) {
        nodes.add(
          NetNode(name: '$prefix$i', type: kind.type, model: kind.models.first),
        );
      }
    }

    // Carry only site ownership that the source brief explicitly attached to
    // inventory. Later site-scoped edits can then resolve from saved plan
    // state without guessing from device names or a stale brief.
    final explicitSiteCounts = BriefSlotPipeline.siteDeviceCounts(text);
    final hasMultipleInventorySites = explicitSiteCounts.length > 1;
    for (final type in deviceKinds.map((kind) => kind.type)) {
      final owned = nodes.where((node) => node.type == type).toList();
      var cursor = 0;
      for (final entry in explicitSiteCounts.entries) {
        final count = entry.value[type] ?? 0;
        for (var i = 0; i < count && cursor < owned.length; i++) {
          final node = owned[cursor++];
          nodes[nodes.indexOf(node)] = NetNode(
            name: node.name,
            type: node.type,
            model: node.model,
            exactModel: node.exactModel,
            modules: node.modules,
            variantKey: node.variantKey,
            mgmtIp: node.mgmtIp,
            siteId: entry.key,
            services: node.services,
            serviceRules: node.serviceRules,
          );
        }
      }
    }

    // Interface naming matches real PT models: ISR routers (2911/4331/
    // 1941...) have GigabitEthernet ports, 2960 switches FastEthernet.
    // (Old code used f0/x everywhere - invalid on 2911 CLI.)
    const gigRouters = ['4331', '4321', '2911', '2901', '1941', '829'];
    final rIf = gigRouters.contains(routerModel) ? 'g' : 'f';
    final routers = nodes.where((n) => n.type == 'router').toList();
    final switches = nodes.where((n) => n.type == 'switch').toList();
    final pcs = nodes.where((n) => n.type == 'pc').toList();
    final servers = nodes.where((n) => n.type == 'server').toList();
    // PCs and servers are both single-port end devices hanging off
    // switches (PC-PT / Server-PT have only FastEthernet0).  Every other
    // wired, non-CLI kind (IP phones, access points, printers, laptops)
    // hangs off a switch the same way, on the port its catalog entry names;
    // wireless-only devices are deliberately NOT endpoints - a cable cannot
    // be invented for a tablet, and PT associates those with the AP itself.
    // ...but the firewall/cloud/modem are NOT access devices: an ASA on a
    // user switch is not the topology that was asked for, so they are wired
    // to the WAN side of the router further down instead.
    const wanSideKinds = {'firewall', 'cloud', 'modem'};
    final wiredExtras = nodes.where((n) {
      final kind = deviceKindOf(n.type);
      return kind != null &&
          kind.wired &&
          !kind.cli &&
          !wanSideKinds.contains(n.type) &&
          !const ['pc', 'server'].contains(n.type);
    }).toList();
    final endpoints = [...pcs, ...servers, ...wiredExtras];
    String endpointPort(String name) {
      final node = nodes.firstWhere((n) => n.name == name);
      final kind = deviceKindOf(node.type);
      return (kind != null && kind.port.isNotEmpty) ? kind.port : 'f0';
    }

    // Base subnet: first CIDR in the instruction, else 192.168.1.0/24.
    // A route destination is NOT the LAN base: "static route to
    // 10.9.0.0/24 via..." used to rebase the whole lab onto the routed
    // network, so CIDRs right after "route to"/"via" are skipped.
    Match? baseCidr;
    for (final m in _rx90.allMatches(text)) {
      final from = (m.start - 24).clamp(0, text.length);
      final head = text.substring(from, m.start).toLowerCase();
      if (!_rx91.hasMatch(head)) {
        baseCidr = m;
        break;
      }
    }
    var base = baseCidr != null
        ? '${baseCidr.group(1)!}/${baseCidr.group(2)!}'
        : '192.168.1.0/24';
    var transitPool = 0;
    var lanPool = 0;

    // EXPLICIT CABLING WINS: "R1 GigabitEthernet0/1 connects to R2 ...",
    // "R1 g0/0 connects to SW1 f0/1", "Connect R1 Serial0/0/0 to R2
    // Serial0/0/0". Normalize long names to g/f/s so one regex covers every
    // spelling and every port depth (a serial port is 0/0/0, not 0/0).
    // (Bug: the old chain ignored requested interfaces, so R1-R2 landed on
    // g0/0 with the LAN subnet, and a router-to-router Serial0/0/0 sentence
    // matched nothing at all because the interface class was g/f only.)
    String norm(String s) => s
        .toLowerCase()
        .replaceAll('gigabitethernet', ' g ')
        .replaceAll('fastethernet', ' f ')
        .replaceAll('serial', ' s ')
        .replaceAll(_rx58, ' ');
    String? node(String w) {
      final w2 = w.toLowerCase().trim();
      // return the CANONICAL node name ('r1' typed in text -> 'R1')
      for (final n in nodes) {
        if (n.name.toLowerCase() == w2) return n.name;
      }
      return null;
    }

    // A serial WAN is a DIFFERENT cable from a LAN link: when the brief says
    // serial / WAN / leased line / back-to-back the transit link is
    // Serial0/0/0, which is also what tells the executor to fit the HWIC-2T
    // and wire the cable with one clocking (DCE) end.
    final wantsSerialWan = _rx92.hasMatch(lower);

    // "PC1-PC5 to SW1 FastEthernet0/2-0/6" and "DHCP1, DNS1, WEB1, AAA1,
    // FTP1 and MAIL1 to SW1 FastEthernet0/7-0/12" are six cables each, not
    // one. The wording is expanded into explicit per-device clauses before
    // the link regexes read it, so the device order and the port order stay
    // paired - reading the range's last name against its first port is how
    // five PCs and six servers collapsed into two cables.
    final normText = expandCablingRanges(
      norm(text),
      endpoints: endpoints,
      switches: switches,
      node: node,
    );

    final linksExplicit = <NetLink>[];
    final fullLink = _rx93;
    for (final m in fullLink.allMatches(normText)) {
      final a = node(m.group(1)!);
      final b = node(m.group(4)!);
      if (a == null || b == null || a == b) continue;
      linksExplicit.add(
        NetLink(
          a: a,
          aIf: '${m.group(2)!}${m.group(3)!}',
          b: b,
          bIf: '${m.group(5)!}${m.group(6)!}',
        ),
      );
    }
    // "R1 and R2 connect ... using g0/1 on both sides"
    final pairLink = _rx94;
    for (final m in pairLink.allMatches(normText)) {
      final a = node(m.group(1)!);
      final b = node(m.group(2)!);
      if (a == null || b == null || a == b) continue;
      linksExplicit.add(
        NetLink(
          a: a,
          aIf: '${m.group(3)!}${m.group(4)!}',
          b: b,
          bIf: '${m.group(3)!}${m.group(4)!}',
        ),
      );
    }
    // Also understand plain English descriptions that omit router names:
    // "Connect the routers to each other using GigabitEthernet0/1 on both
    // sides." This is unambiguous only for a two-router plan.
    final unnamedRouterPair = _rx95.firstMatch(normText);
    if (unnamedRouterPair != null && routers.length == 2) {
      final iface =
          '${unnamedRouterPair.group(1)!}${unnamedRouterPair.group(2)!}';
      linksExplicit.add(
        NetLink(
          a: routers[0].name,
          aIf: iface,
          b: routers[1].name,
          bIf: iface,
          cable: lower.contains('crossover') ? 'copper-cross' : null,
        ),
      );
    }
    // "PC1 connects to SW1 FastEthernet0/2" (end-device side has only
    // Fa0 - same for "SRV1 connects to SW1 FastEthernet0/4"), and
    // "PH1 Port 1 connects to SW1 FastEthernet0/5" for the kinds whose
    // interfaces are not named Fa0/Gi0 (IP phone, access point, modem).
    final pcLink = _rx96;
    for (final m in pcLink.allMatches(normText)) {
      final pc = node(m.group(1)!);
      final other = node(m.group(2)!);
      if (pc == null || other == null) continue;
      if (!endpoints.any((p) => p.name.toLowerCase() == pc.toLowerCase())) {
        continue;
      }
      linksExplicit.add(
        NetLink(
          a: other,
          aIf: '${m.group(3)!}${m.group(4)!}',
          b: pc,
          bIf: endpointPort(pc), // PC-PT: one port; phone/AP: Port 1
        ),
      );
    }
    // Accept both ordinary imperative and abbreviated endpoint-first forms:
    // "Connect PC1 to SW1 FastEthernet0/2" and
    // "PC2 to SW1 FastEthernet0/3". The older parser only accepted
    // "PC1 connects to SW1 FastEthernet0/2".
    final endpointFirstLink = _rx97;
    for (final m in endpointFirstLink.allMatches(normText)) {
      final ep = node(m.group(1)!);
      final sw = node(m.group(2)!);
      if (ep == null || sw == null) continue;
      if (!endpoints.any((p) => p.name.toLowerCase() == ep.toLowerCase()) ||
          !switches.any((s) => s.name.toLowerCase() == sw.toLowerCase())) {
        continue;
      }
      linksExplicit.add(
        NetLink(
          a: sw,
          aIf: '${m.group(3)!}${m.group(4)!}',
          b: ep,
          bIf: endpointPort(ep),
        ),
      );
    }
    // Some natural descriptions put the switch port first:
    // "SW1 FastEthernet0/2 to PC1". Accept that direction too.
    final switchFirstLink = _rx98;
    for (final m in switchFirstLink.allMatches(normText)) {
      final sw = node(m.group(1)!);
      final ep = node(m.group(4)!);
      if (sw == null || ep == null) continue;
      if (!switches.any((s) => s.name.toLowerCase() == sw.toLowerCase()) ||
          !endpoints.any((p) => p.name.toLowerCase() == ep.toLowerCase())) {
        continue;
      }
      linksExplicit.add(
        NetLink(
          a: sw,
          aIf: '${m.group(2)!}${m.group(3)!}',
          b: ep,
          bIf: endpointPort(ep),
        ),
      );
    }
    final portLink = _rx99;
    for (final m in portLink.allMatches(normText)) {
      final ep = node(m.group(1)!);
      final other = node(m.group(3)!);
      if (ep == null || other == null) continue;
      if (!endpoints.any((p) => p.name.toLowerCase() == ep.toLowerCase())) {
        continue;
      }
      linksExplicit.add(
        NetLink(
          a: other,
          aIf: '${m.group(4)!}${m.group(5)!}',
          b: ep,
          bIf: 'port${m.group(2)!}',
        ),
      );
    }
    final links = <NetLink>[];
    final seen = <String>{};
    void addLink(NetLink link) {
      final key = link.a.compareTo(link.b) <= 0
          ? '${link.a}|${link.aIf}|${link.b}|${link.bIf}'
          : '${link.b}|${link.bIf}|${link.a}|${link.aIf}';
      if (seen.add(key)) links.add(link);
    }

    for (final l in linksExplicit) {
      addLink(l);
    }
    // A link whose interfaces are Serial ports IS a serial cable, whichever
    // sentence produced it, and exactly one end clocks.  The brief may name
    // that end ("R1 is the only DCE end"); when it does not, the first end
    // does, so the plan, the cable and the generated `clock rate` can never
    // disagree about which side is the DCE one.
    final namedDce = _rx100.firstMatch(text)?.group(1);
    for (var i = 0; i < links.length; i++) {
      final l = links[i];
      if (!l.isSerial) continue;
      final clocksB =
          namedDce != null && namedDce.toLowerCase() == l.b.toLowerCase();
      links[i] = NetLink(
        a: l.a,
        aIf: l.aIf,
        b: l.b,
        bIf: l.bIf,
        cable: l.cable ?? 'serial',
        exactPorts: l.exactPorts,
        dce: l.dce ?? (clocksB ? 'b' : 'a'),
      );
    }

    bool linkedTo(String name) => links.any((l) => l.a == name || l.b == name);
    bool cabledToRouter(String name) => links.any(
      (l) =>
          (l.a == name && routers.any((r) => r.name == l.b)) ||
          (l.b == name && routers.any((r) => r.name == l.a)),
    );
    bool cabledTogether(String a, String b) =>
        links.any((l) => (l.a == a && l.b == b) || (l.a == b && l.b == a));
    // The routers the BRIEF cabled to each other. Only these stop the layout
    // from adding a transit link: a router the layout itself chained earlier
    // must still get its next link, or a three-router plan loses one.
    final briefRouters = <String>{
      for (final r in routers)
        if (cabledToRouter(r.name)) r.name,
    };

    // VLAN extraction runs BEFORE the layout: a multi-VLAN plan is addressed
    // per VLAN (see below) and its switches are trunked, so the slot list has
    // to exist before either the cabling or the LAN pass runs.
    for (final m in _rx101.allMatches(lower)) {
      final v = int.parse(m.group(1)!);
      // "pcs in vlan 10 servers in vlan 10" names the same VLAN twice:
      // the list is a SET of slots, not a tally of mentions.
      if (!vlans.contains(v)) vlans.add(v);
    }
    // "VLAN 10 and 20", "vlans 10, 20, 30" - a list after one keyword.  A bare
    // SPACE separates the numbers too: the casual-English normalizer trims
    // punctuation off each word, so "VLANs 10, 20, 30 and 40" reaches this
    // parser as "vlans 10 20 30 and 40" and a comma-only list matched none of
    // it - the four VLANs became none, and a router-on-a-stick lab was planned
    // as one flat LAN with two PCs.
    for (final m in _rx102.allMatches(lower)) {
      for (final d in _rx36.allMatches(m.group(1)!)) {
        final v = int.parse(d.group(0)!);
        if (v > 0 && v <= 4094 && !vlans.contains(v)) vlans.add(v);
      }
    }
    // "two vlans", "8 pcs with 3 vlans", "divided into 4 vlans": a COUNT of
    // VLANs names no IDs, and until now it named nothing at all - the brief's
    // VLANs were dropped without a word and the lab came back flat. With no
    // IDs stated, the count gets the IDs a course lab uses, 10, 20, 30...;
    // the plan lists them, so the choice is visible and can be corrected.
    if (vlans.isEmpty) {
      for (final m in _vlanCount.allMatches(lower)) {
        final n = int.parse(m.group(1)!);
        if (n < 2 || n > 32) continue;
        vlans.addAll([for (var i = 1; i <= n; i++) 10 * i]);
        break;
      }
    }
    // Router-on-a-stick is the default meaning of VLANs + a router-switch
    // link: one trunk, one dot1Q sub-interface per VLAN. The flag drives
    // the adapter, the addressing, the DHCP pools - and the layout below,
    // which trunks the switches together instead of giving each one its own
    // router uplink (two uplinks would mean the same VLAN subnet twice).
    final wantsInterVlan =
        vlans.isNotEmpty &&
        nodes.any((n) => n.type == 'router') &&
        nodes.any((n) => n.type == 'switch') &&
        !lower.contains('flat network');
    // Which VLAN the wording pinned each device kind to: "pcs in vlan 10",
    // "vlan 20 for the guest access points". Unpinned VLANs keep the
    // round-robin spread the planner has always used.
    final vlanRoles = _vlanRolesFrom(lower);

    // Deterministic layout for whatever the brief left out.  The rules exist
    // so that a brief written as a device list - "2 routers 2 switches 1
    // server and 4 pcs" - produces the topology that list describes: every
    // switch is uplinked to a router (the LAN side), never left floating,
    // and the end devices are spread across the switches instead of piling
    // onto the first one.
    //
    // It used to run only when the brief cabled NOTHING, so a single
    // explicit cable ("Connect R1 GigabitEthernet0/0 to SW1 FastEthernet0/1")
    // silently dropped the serial link, the PCs and the servers. Each rule
    // below now only adds what is missing, on the first free port.
    //
    // Topology shape words are cabling, not just drawing: a ring closes
    // the router chain into a loop, a mesh adds the chords the router
    // ports allow, a bus chains the switches along one backbone.
    // (LayoutRequest only restyles pixels; until now "ring topology"
    // was drawn as a ring over chain/star cables.)
    final shape = _topologyShapeOf(lower);
    final shapeAssumptions = <String>[];
    final wanIf = wantsSerialWan ? 's0/0/0' : '${rIf}0/0';
    // A router in the middle of the chain needs a DIFFERENT port for each
    // WAN link. Handing every link s0/0/0 gave R2 two cables on one
    // interface - the validator reported it as an interface used by 2 links
    // with a duplicate IP, and a physical router has one port there.
    String freeIface(String router, String want) {
      final used = <String>{
        for (final l in links)
          for (final e in [MapEntry(l.a, l.aIf), MapEntry(l.b, l.bIf)])
            if (e.key == router) e.value.toLowerCase(),
      };
      if (!used.contains(want.toLowerCase())) return want;
      for (var unit = 0; unit < 4; unit++) {
        for (var slot = 0; slot < 4; slot++) {
          final candidate = want.toLowerCase().startsWith('s')
              ? 's$slot/$unit'
              : '$rIf$slot/$unit';
          if (!used.contains(candidate)) return candidate;
        }
      }
      return want;
    }

    void addRouterLink(String left, String right) {
      if (cabledTogether(left, right)) return;
      addLink(
        NetLink(
          a: left,
          aIf: freeIface(left, wanIf),
          b: right,
          bIf: freeIface(right, wanIf),
          cable: wantsSerialWan ? 'serial' : null,
          dce: wantsSerialWan ? (namedDce ?? 'a') : null,
        ),
      );
    }

    int routerLinkCount(String router) =>
        links.where((l) => l.a == router || l.b == router).length;

    // Routers chain through their transit links first, so the LAN
    // interfaces handed out below never collide with the WAN pair.
    for (var i = 0; i + 1 < routers.length; i++) {
      final left = routers[i].name;
      final right = routers[i + 1].name;
      if (cabledTogether(left, right)) continue;
      if (briefRouters.contains(left) || briefRouters.contains(right)) {
        continue;
      }
      addRouterLink(left, right);
    }
    if (shape == 'ring' && routers.length >= 3) {
      final first = routers.first.name;
      final last = routers.last.name;
      if (!briefRouters.contains(first) && !briefRouters.contains(last)) {
        addRouterLink(last, first);
        shapeAssumptions.add(
          'Ring topology: the routers are cabled in a loop '
          '($first through $last and back to $first), so the transit '
          'path has two ways round.',
        );
      }
    } else if (shape == 'mesh' && routers.length >= 3) {
      var skipped = 0;
      for (var i = 0; i < routers.length; i++) {
        for (var j = i + 2; j < routers.length; j++) {
          final left = routers[i].name;
          final right = routers[j].name;
          if (cabledTogether(left, right)) continue;
          if (briefRouters.contains(left) || briefRouters.contains(right)) {
            continue;
          }
          final roomLeft =
              routerLinkCount(left) < routerPortCapacity(routers[i].model);
          final roomRight =
              routerLinkCount(right) < routerPortCapacity(routers[j].model);
          if (!roomLeft || !roomRight) {
            skipped++;
            continue;
          }
          addRouterLink(left, right);
        }
      }
      shapeAssumptions.add(
        skipped == 0
            ? 'Mesh topology: every router pair is cabled directly.'
            : 'Mesh topology was requested, but $skipped router pair(s) '
                  'were left uncabled because the router models do not '
                  'have enough ports for a full mesh; every chord that '
                  'fits is wired.',
      );
    }
    // Bus-chained switches share the head switch's LAN: recorded here,
    // merged into trunkedFrom in the uplink pass so the addressing pass
    // addresses their endpoints transitively down the backbone.
    final busTrunkedFrom = <String, String>{};
    // A daisy-chain is the bus backbone by another name: switches in
    // a line, the head one uplinked.
    if ((shape == 'bus' || shape == 'chain') && switches.length >= 2) {
      String? freeSwitchPort(String device) {
        for (var port = 24; port >= 1; port--) {
          final candidate = 'Fa0/$port';
          final used = links.any(
            (l) =>
                (l.a == device &&
                    l.aIf.toLowerCase() == candidate.toLowerCase()) ||
                (l.b == device &&
                    l.bIf.toLowerCase() == candidate.toLowerCase()),
          );
          if (!used) return candidate;
        }
        return null;
      }

      var chained = 0;
      for (var i = 0; i + 1 < switches.length; i++) {
        final left = switches[i].name;
        final right = switches[i + 1].name;
        if (cabledTogether(left, right)) continue;
        final leftIf = freeSwitchPort(left);
        final rightIf = freeSwitchPort(right);
        if (leftIf == null || rightIf == null) continue;
        addLink(NetLink(a: left, aIf: leftIf, b: right, bIf: rightIf));
        busTrunkedFrom[right] = left;
        chained++;
      }
      if (chained > 0) {
        shapeAssumptions.add(
          shape == 'chain'
              ? 'Daisy-chain topology: the switches are chained '
                    'switch-to-switch in a line.'
              : 'Bus topology: the switches are chained switch-to-switch '
                    'along one backbone.',
        );
      }
    }
    // One LAN uplink per switch, spread over the routers BY CAPACITY: a
    // router can only carry as many copper ports as its model has, and the
    // old round-robin handed a fourth interface to an ISR 4331, which has
    // three - the build then either remapped the cable onto a wrong-medium
    // port or refused it. Routers are visited round-robin but a full one is
    // skipped; a switch that fits nowhere trunks to a cabled sibling, and
    // the addressing pass puts its endpoints on that sibling's LAN.
    final routerUplinks = <String, int>{};
    String nextRouterIface(String router) {
      final used = <String>{
        for (final l in links)
          for (final e in [MapEntry(l.a, l.aIf), MapEntry(l.b, l.bIf)])
            if (e.key == router) e.value.toLowerCase(),
      };
      var n = (routerUplinks[router] ?? 0) + 1;
      while (used.contains('${rIf}0/$n')) {
        n++;
      }
      routerUplinks[router] = n;
      return '${rIf}0/$n';
    }

    // The copper ports of `router` already claimed by a link. Serial WAN
    // ports count too: a port is a port, whichever family it is.
    int routerPortsUsed(String router) => links
        .expand((l) => [MapEntry(l.a, l.aIf), MapEntry(l.b, l.bIf)])
        .where((e) => e.key == router)
        .length;

    NetNode? routerWithRoom(int startAt, {String? siteId}) {
      for (var k = 0; k < routers.length; k++) {
        final r = routers[(startAt + k) % routers.length];
        if (siteId != null && r.siteId != siteId) continue;
        if (routerPortsUsed(r.name) < routerPortCapacity(r.model)) return r;
      }
      return null;
    }

    // switch -> the cabled sibling it trunked to (empty when the switch got
    // its own router uplink). The addressing pass reads this.
    final trunkedFrom = <String, String>{};
    // A single explicit LAN is one broadcast domain. With one router,
    // automatically cable sibling access switches to each other instead of
    // generating one routed interface and a guessed subnet per switch.
    // Leave explicit cabling, VLANs and multi-site or WAN briefs alone.
    final explicitFlatLan =
        routers.length == 1 &&
        switches.length > 1 &&
        linksExplicit.isEmpty &&
        !wantsInterVlan &&
        vlans.isEmpty &&
        !hasMultipleInventorySites &&
        shape == null &&
        _rx106.allMatches(lower).length == 1 &&
        RegExp(
          r'\b(?:on|in|using)\s+(?:the\s+)?(?:same\s+)?lan\s+(?:subnet\s+)?\d',
        ).hasMatch(lower);
    if (explicitFlatLan) {
      shapeAssumptions.add(
        'The access switches share the requested LAN and one gateway.',
      );
    }
    for (var i = 0; i < switches.length; i++) {
      if (explicitFlatLan && i > 0) {
        final parent = switches[i - 1].name;
        final child = switches[i].name;
        trunkedFrom[child] = parent;
        addLink(NetLink(a: parent, aIf: 'f0/2', b: child, bIf: 'f0/1'));
        continue;
      }
      final r = routerWithRoom(
        i,
        siteId: hasMultipleInventorySites ? switches[i].siteId : null,
      );
      if (routers.isEmpty && i == 0) {
        // A plan with switches and no router at all - "two switches and
        // three pcs" - is one layer-2 network, and this first switch is its
        // root: the others trunk to it below, its access ports stay free.
        continue;
      }
      if (busTrunkedFrom.containsKey(switches[i].name)) {
        trunkedFrom[switches[i].name] = busTrunkedFrom[switches[i].name]!;
        continue;
      }
      if (r == null) {
        // Every router port is taken. A daisy-chained access switch keeps
        // the design alive: its endpoints share the sibling's LAN, and the
        // assumption below says so instead of leaving a floating device.
        final name = switches[i].name;
        String? host;
        for (final s in switches) {
          if (s.name == name ||
              (hasMultipleInventorySites &&
                  switches[i].siteId != null &&
                  s.siteId != switches[i].siteId)) {
            continue;
          }
          if (!linkedTo(s.name) &&
              !trunkedFrom.containsKey(s.name) &&
              !(routers.isEmpty && s.name == switches.first.name)) {
            continue;
          }
          final capacity = switchPortCapacity(s.model);
          final taken = {
            for (final l in links)
              for (final e in [MapEntry(l.a, l.aIf), MapEntry(l.b, l.bIf)])
                if (e.key == s.name)
                  if (_rx103.hasMatch(e.value.toLowerCase()))
                    int.parse(
                      _rx104.firstMatch(e.value.toLowerCase())!.group(1)!,
                    ),
          };
          for (var port = capacity; port >= 23; port--) {
            if (!taken.contains(port)) {
              host = s.name;
              trunkedFrom[name] = host;
              addLink(NetLink(a: host, aIf: 'f0/$port', b: name, bIf: 'f0/24'));
              break;
            }
          }
          if (host != null) break;
        }
        continue;
      }
      // A switch the brief already cabled keeps exactly the cable it was
      // given — except the head of a bus backbone, which is chained to
      // its sibling switches AND uplinked to the router; without that
      // one uplink the chained switches (and everything on them) float
      // unaddressed with no path to the router.
      if (linkedTo(switches[i].name) &&
          !((shape == 'bus' || shape == 'chain') && i == 0)) {
        continue;
      }
      addLink(
        NetLink(
          a: r.name,
          aIf: nextRouterIface(r.name),
          b: switches[i].name,
          bIf: 'f0/1',
        ),
      );
    }
    // End devices: user devices split evenly across the switches (SW1
    // first, so the first LAN is the busier one), and the servers stay on
    // the first switch's LAN - a brief that names servers and switches but
    // not their location means "the server room", not "one per switch".
    // A device the brief already cabled keeps its cable, and the ports it
    // used are not handed out a second time.
    final userDevices = endpoints
        .where((n) => n.type != 'server' && !linkedTo(n.name))
        .toList();
    final serverDevices = endpoints
        .where((n) => n.type == 'server' && !linkedTo(n.name))
        .toList();
    final usedPorts = <String, Set<int>>{};
    for (final l in links) {
      for (final e in [MapEntry(l.a, l.aIf), MapEntry(l.b, l.bIf)]) {
        final port = _rx103.firstMatch(e.value.toLowerCase());
        if (port == null) continue;
        (usedPorts[e.key] ??= <int>{}).add(int.parse(port.group(1)!));
      }
    }
    void attach(String host, List<NetNode> devices, {String? prefix}) {
      for (final device in devices) {
        if (prefix == null) {
          final used = usedPorts.putIfAbsent(host, () => <int>{});
          var port = used.isEmpty
              ? 2
              : used.reduce((a, b) => a > b ? a : b) + 1;
          while (used.contains(port)) {
            port++;
          }
          used.add(port);
          addLink(
            NetLink(
              a: host,
              aIf: 'f0/$port',
              b: device.name,
              bIf: endpointPort(device.name),
            ),
          );
        } else {
          final port = (usedPorts[host] = usedPorts[host] ?? <int>{}).length;
          addLink(
            NetLink(
              a: host,
              aIf: '$prefix$port',
              b: device.name,
              bIf: endpointPort(device.name),
            ),
          );
        }
      }
    }

    if (switches.isNotEmpty) {
      for (final device in [
        ...userDevices,
        ...serverDevices,
      ].where((n) => hasMultipleInventorySites && n.siteId != null)) {
        final local = switches.where((s) => s.siteId == device.siteId).toList();
        if (local.isEmpty) continue;
        final withRoom = local
            .where(
              (s) =>
                  (usedPorts[s.name]?.length ?? 0) <
                  switchPortCapacity(s.model) - 1,
            )
            .toList();
        final pool = withRoom.isEmpty ? local : withRoom;
        pool.sort(
          (a, b) => (usedPorts[a.name]?.length ?? 0).compareTo(
            usedPorts[b.name]?.length ?? 0,
          ),
        );
        attach(pool.first.name, [device]);
      }
      userDevices.removeWhere((n) => linkedTo(n.name));
      serverDevices.removeWhere((n) => linkedTo(n.name));
      final per = userDevices.length ~/ switches.length;
      final extra = userDevices.length % switches.length;
      var taken = 0;
      for (var s = 0; s < switches.length; s++) {
        final count = per + (s < extra ? 1 : 0);
        attach(switches[s].name, userDevices.sublist(taken, taken + count));
        taken += count;
      }
      // Servers fill the first switch's LAN, then overflow to the next
      // switch with room. Pinning every server to SW1 while SW1 also
      // carried its share of 30 PCs ran a 2960 past its 24 ports, and the
      // validator refused the build with one finding per homeless cable.
      const maxAccessPorts = 22; // f0/2..f0/22: the uplink keeps f0/1
      var host = 0;
      for (final srv in serverDevices) {
        while (host < switches.length &&
            (usedPorts[switches[host].name]?.length ?? 0) >= maxAccessPorts) {
          host++;
        }
        // Every switch full: the last one takes it anyway, and the
        // validator reports the port it does not have - inventing a switch
        // is not this pass's call.
        attach(
          switches[host < switches.length ? host : switches.length - 1].name,
          [srv],
        );
      }
    } else if (routers.isNotEmpty) {
      // No switch to hang them off: the routers themselves are the LAN.
      //
      // One router interface takes ONE cable, so every endpoint gets its own
      // interface, spread over the routers in order. Handing them all to
      // g0/0 (what this did) put a cable per PC on a single port - a port a
      // physical router does not have - and left the addressing pass with no
      // LAN to put them on, so the plan shipped with every PC at 0.0.0.0 and
      // one blocking finding per device: "1 router and 3 pcs" could not be
      // built and no reply could clear it.
      final lan = <NetNode>[...userDevices, ...serverDevices];

      /// The LAN interfaces a router is modelled with, the same four
      /// [PlanRepairService] hands out.
      const routerLanPorts = 4;
      Set<String> usedRouterPorts(String router) => <String>{
        for (final l in links)
          for (final e in [MapEntry(l.a, l.aIf), MapEntry(l.b, l.bIf)])
            if (e.key == router) e.value.toLowerCase(),
      };
      String? freeLanPort(String router) {
        final used = usedRouterPorts(router);
        for (var port = 0; port < routerLanPorts; port++) {
          final candidate = '${rIf}0/$port';
          if (!used.contains(candidate)) return candidate;
        }
        return null;
      }

      // How many interfaces are actually free: the WAN chain has already
      // spent some of them, so counting four per router would promise a cable
      // the router has no port for - and the loop below then dropped the
      // devices it could not cable, one silent gap per device.
      var room = 0;
      for (final router in routers) {
        final used = usedRouterPorts(router.name);
        for (var port = 0; port < routerLanPorts; port++) {
          if (!used.contains('${rIf}0/$port')) room++;
        }
      }

      // An uplink to put a new switch on: the first router interface still
      // free. When there is none, the lab has more endpoints than its routers
      // can hold and no route to a switch either - the loop below cables what
      // it can and the validator reports the rest, which is the truth.
      String? uplinkHost;
      String? uplinkPort;
      for (final router in routers) {
        final candidate = freeLanPort(router.name);
        if (candidate == null) continue;
        uplinkHost = router.name;
        uplinkPort = candidate;
        break;
      }

      if (lan.length > room && uplinkHost != null && uplinkPort != null) {
        // More endpoints than the routers have interfaces: that lab needs the
        // switch a person would draw, so it gets one rather than an interface
        // that does not exist.
        final sw = NetNode(
          name: 'SW${switches.length + 1}',
          type: 'switch',
          model: bestSwitchModel(lower),
        );
        nodes.add(sw);
        switches.add(sw);
        addLink(
          NetLink(a: uplinkHost, aIf: uplinkPort, b: sw.name, bIf: 'f0/1'),
        );
        attach(sw.name, lan);
      } else {
        for (final device in lan) {
          String? host;
          String? port;
          for (final router in routers) {
            final candidate = freeLanPort(router.name);
            if (candidate == null) continue;
            host = router.name;
            port = candidate;
            break;
          }
          if (host == null || port == null) break;
          addLink(
            NetLink(
              a: host,
              aIf: port,
              b: device.name,
              bIf: endpointPort(device.name),
            ),
          );
        }
      }
    }

    // EtherChannel takes two interfaces that face each other. The layout
    // above gives each switch its own router uplink, so a brief that asks
    // for a bundle between the switches without cabling one still needs the
    // cable to exist: the first two switches get a two-member bundle on
    // their last ports (f0/23, f0/24 - the classic uplink pair). Hoisted
    // here because the security block below reads the same flag, and the
    // channel-group lines only make sense once the links are real.
    final wantsEtherChannel = _mentionsControl(lower, [
      'etherchannel',
      'ether channel',
      'port-channel',
      'port channel',
      'lacp',
      'pagp',
      'channel group',
    ]);
    if (wantsEtherChannel && switches.length >= 2) {
      final bundleA = switches[0].name;
      final bundleB = switches[1].name;
      final cabled = links.any(
        (l) =>
            (l.a == bundleA && l.b == bundleB) ||
            (l.a == bundleB && l.b == bundleA),
      );
      if (!cabled) {
        for (var i = 0; i < 2; i++) {
          links.add(
            NetLink(
              a: bundleA,
              aIf: 'f0/${23 + i}',
              b: bundleB,
              bIf: 'f0/${23 + i}',
            ),
          );
        }
      }
    }

    // Firewall / cloud / modem chain onto the WAN side of the first router.
    // This runs whether or not the brief cabled anything explicitly: a
    // firewall belongs between the LAN and the internet, and a cloud that
    // hangs off nothing is not the device that was asked for.  A device the
    // brief already cabled is left exactly where the brief put it.
    //
    // The firewalls CHAIN between that router and the edge device:
    // R1:<next free> - FW1 g1/1, FW1 g1/2 - FW2 g1/1, ... last - edge. The
    // old version cabled only the FIRST firewall and hardcoded the router
    // side to g0/2, which the switch pass had already handed to a switch -
    // R1 answered "interface used by 2 links" and the second ASA shipped
    // standing alone.
    final fwNodes = nodes.where((n) => n.type == 'firewall').toList();
    final edgeNodes = nodes
        .where((n) => n.type == 'cloud' || n.type == 'modem')
        .toList();
    var edgeUpstream = '';
    var edgeUpstreamIf = '';
    if (fwNodes.isNotEmpty) {
      // The chain starts at a router with a free copper port - the edge
      // competes with switch uplinks for the same ports, and a router the
      // switch pass filled left the firewalls uncabled. When no router has
      // room, the first switch takes the chain (the honest fallback the
      // no-router briefs already used).
      var prev = '';
      var prevIf = '';
      final fwHost = routerWithRoom(0);
      if (fwHost != null) {
        prev = fwHost.name;
        prevIf = nextRouterIface(prev);
      } else if (switches.isNotEmpty) {
        prev = switches.first.name;
        // The switch-only trunk pass already took f0/24, and the endpoint
        // pass fills f0/2 upward - take the highest port still free.
        final used = <String>{
          for (final l in links)
            for (final e in [MapEntry(l.a, l.aIf), MapEntry(l.b, l.bIf)])
              if (e.key == prev) e.value.toLowerCase(),
        };
        var port = 24;
        while (port > 2 && used.contains('f0/$port')) {
          port--;
        }
        prevIf = 'f0/$port';
      }
      for (final fw in fwNodes) {
        if (linkedTo(fw.name)) {
          // The brief cabled this firewall itself: the chain continues from
          // it, on the outside interface the edge link below already used.
          prev = fw.name;
          prevIf = 'g1/2';
          continue;
        }
        if (prev.isEmpty) break;
        links.add(NetLink(a: prev, aIf: prevIf, b: fw.name, bIf: 'g1/1'));
        prev = fw.name;
        prevIf = 'g1/2';
      }
      edgeUpstream = prev;
      edgeUpstreamIf = prevIf;
    } else if (edgeNodes.isNotEmpty) {
      // A brief that names ONLY an edge device ("should i use ... cloud
      // services?" parses to a Cloud-PT) has nothing to hang it off: this
      // used to call switches.first on an empty list and throw, which the
      // chat swallowed into "no plan". A device the brief never cabled is
      // handled by the uncabled-device pass below, so the link is skipped
      // rather than invented.
      if (routers.isNotEmpty) {
        edgeUpstream = routers.first.name;
        edgeUpstreamIf = nextRouterIface(edgeUpstream);
      } else if (switches.isNotEmpty) {
        edgeUpstream = switches.first.name;
        edgeUpstreamIf = 'f0/24';
      }
    }
    if (edgeNodes.isNotEmpty &&
        !linkedTo(edgeNodes.first.name) &&
        edgeUpstream.isNotEmpty) {
      final kind = deviceKindOf(edgeNodes.first.type);
      links.add(
        NetLink(
          a: edgeUpstream,
          aIf: edgeUpstreamIf,
          b: edgeNodes.first.name,
          bIf: (kind != null && kind.port.isNotEmpty) ? kind.port : 'port1',
        ),
      );
    }

    /// The interface an address belongs on for a device the plan never
    /// cabled: its first cable, else the port its kind names.
    String ifaceOfNode(String name) {
      for (final l in links) {
        if (l.a == name) return l.aIf;
        if (l.b == name) return l.bIf;
      }
      return endpointPort(name);
    }

    // ADDRESSING: explicit CIDRs in the instruction are placed where they
    // belong. A stated /30 or /31 is a point-to-point link; anything wider is
    // a LAN. Handing a stated /24 to the router-to-router link is what made a
    // two-site brief unbuildable: the transit link claimed the HQ LAN block,
    // the LAN below it was then derived from that same /24, and the plan left
    // the gate with "Duplicate IP 192.168.10.1 on R1 and R1 g0/0" - a finding
    // the user could not clear by any phrasing, because every stated subnet
    // was consumed the same way.
    // A routed destination ("static route to 10.9.0.0/24 via...") is a
    // remote network the plan reaches, not a LAN it sits on: it stays
    // out of the LAN/transit queues (but still counts as used, so a
    // derived block never lands on it).
    final allStated = _rx90.allMatches(text).toList();
    bool isRouteDestination(Match m) {
      final from = (m.start - 24).clamp(0, text.length);
      final head = text.substring(from, m.start).toLowerCase();
      return _rx91.hasMatch(head);
    }

    final stated = [
      for (final m in allStated)
        if (!isRouteDestination(m)) '${m.group(1)!}/${m.group(2)!}',
    ];
    // With only two routers and one cable, "on 10.0.0.0/8" is the
    // link's subnet. Reserving it as a LAN that does not exist also blocks
    // every generated 10.x transit subnet. Leave explicitly named LANs and
    // multi-link topologies on their normal scoped allocation path.
    final directPairSubnet =
        nodes.length == 2 &&
            routers.length == 2 &&
            links.length == 1 &&
            stated.length == 1 &&
            allStated.length == 1 &&
            RegExp(
              r'\b(?:on|over)\s+$',
              caseSensitive: false,
            ).hasMatch(text.substring(0, allStated.single.start))
        ? stated.single
        : null;
    final statedTransit = <String>[];
    final statedLan = <String>[];
    for (final c in stated) {
      final prefix = int.tryParse(c.split('/').last) ?? 24;
      // A lone ordinary LAN can legitimately request a /30. A /31 or /32
      // cannot serve as a shared host LAN; keep that request for the capacity gate.
      (c == directPairSubnet || (prefix >= 30 && routers.length >= 2)
              ? statedTransit
              : statedLan)
          .add(c);
    }
    // Every subnet the brief claims or an earlier LAN already holds, so a
    // derived block never lands on a taken one.
    final usedSubnets = <String>{
      ...stated,
      for (final m in allStated) '${m.group(1)!}/${m.group(2)!}',
    };
    final addressConflicts = <String>{};
    bool overlapsCidr(String a, String b) {
      final x = a.split('/'), y = b.split('/');
      final px = int.tryParse(x.last), py = int.tryParse(y.last);
      if (px == null || py == null) return false;
      return sameNetwork(x.first, y.first, py) ||
          sameNetwork(y.first, x.first, px);
    }

    bool claimDerived(String candidate) {
      // A default route is not an allocation. A more specific stated LAN
      // or transit block must not accidentally receive a second assignment.
      if (usedSubnets.any(
        (c) => !c.endsWith('/0') && overlapsCidr(candidate, c),
      )) {
        return false;
      }
      usedSubnets.add(candidate);
      return true;
    }

    final lanQueue = <String>[...statedLan];
    // A stated LAN subnet that the brief tied to a site ("192.168.20.0/24 at
    // the branch") belongs to that site's LANs. The sites are matched in the
    // order they were named, because the qualifier a brief uses here ("HQ") is
    // not always the label its site list uses ("Site A"). Anything left over
    // goes to the remaining LANs in order, exactly as before.
    final siteLanBlock = <int, String>{};
    final siteLanLast = <int, String>{};
    final scopeReader = RequirementScopeReader(text);
    final siteSubnetQueues = <String, List<String>>{};
    final vlanSubnetQueues = <String, String>{};
    for (final match in _rx90.allMatches(text)) {
      final cidr = '${match.group(1)}/${match.group(2)}';
      if ((int.tryParse(match.group(2)!) ?? 24) >= 30) continue;
      if (isRouteDestination(match) || statedTransit.contains(cidr)) continue;
      final context = scopeReader.contextAt(match.start, end: match.end);
      if (context.vlanId != null) {
        vlanSubnetQueues['${context.siteId ?? ''}|${context.vlanId}'] = cidr;
        lanQueue.remove(cidr);
      } else if (context.siteId != null) {
        (siteSubnetQueues[context.siteId!] ??= []).add(cidr);
        lanQueue.remove(cidr);
      }
    }
    if (siteSubnetQueues.isEmpty &&
        vlanSubnetQueues.isEmpty &&
        siteRouters.isNotEmpty) {
      final qualified = [
        for (final c in statedLan)
          if (brief_reader.subnetSitsAtASite(text, c)) c,
      ];
      for (var i = 0; i < qualified.length && i < siteRouters.length; i++) {
        siteLanBlock[i] = qualified[i];
        lanQueue.remove(qualified[i]);
      }
    }
    if (siteSubnetQueues.isEmpty &&
        siteLanBlock.isEmpty &&
        vlanSubnetQueues.isEmpty) {
      // Keep the established unscoped addressing order; site-specific queues
      // are relevant only when the brief actually assigns a subnet to a site.
      siteLanLast.clear();
    }
    final lanBase = statedLan.isNotEmpty ? statedLan.first : base;

    String derivedLanSubnet() {
      final b = lanBase.split('/');
      final o = b[0].split('.');
      for (var guard = 0; guard < 254; guard++) {
        final k = lanPool++;
        var third = (int.tryParse(o[2]) ?? 0) + k;
        third = third.clamp(0, 254);
        final candidate = '${o[0]}.${o[1]}.$third.0/24';
        if (claimDerived(candidate)) return candidate;
      }
      for (int k = 0; k < 4096; k++) {
        final candidate = '172.${16 + (k >> 8)}.${k & 255}.0/24';
        if (claimDerived(candidate)) return candidate;
      }
      addressConflicts.add(
        'No disjoint LAN address block was found. Specify an available subnet.',
      );
      return '192.168.250.0/24'; // Suppressed by the review gate.
    }

    /// The next free /24 in a block: "192.168.10.0/24" -> "192.168.11.0/24".
    String blockAfter(String block) {
      final o = block.split('/').first.split('.');
      var third = int.tryParse(o[2]) ?? 0;
      for (var i = 1; i < 254; i++) {
        third += 1;
        if (third > 254) break;
        final candidate = '${o[0]}.${o[1]}.$third.0/24';
        if (claimDerived(candidate)) return candidate;
      }
      return derivedLanSubnet();
    }

    String freshTransit() {
      for (var guard = 0; guard < 65536; guard++) {
        final n = transitPool++ * 4;
        final candidate =
            '10.${(n >> 16) & 255}.${(n >> 8) & 255}.${n & 255}/30';
        if (claimDerived(candidate)) return candidate;
      }
      addressConflicts.add(
        'No disjoint transit block was found. Specify a routed-link subnet.',
      );
      return '10.0.0.0/30'; // Suppressed by the review gate.
    }

    String nextSubnet(bool transit) {
      if (transit) {
        if (statedTransit.isNotEmpty) return statedTransit.removeAt(0);
        return freshTransit();
      }
      if (lanQueue.isNotEmpty) return lanQueue.removeAt(0);
      return derivedLanSubnet();
    }

    // Which site each router belongs to: the nodes are created in the order
    // the brief listed the sites, so the per-site router counts name them
    // ("Site A ... 2 routers ... Site B ... 1 router" -> R1, R2 and R3).
    final routerSite = <String, int>{};
    if (siteRouters.fold<int>(0, (a, b) => a + b) == routers.length) {
      var i = 0;
      for (var s = 0; s < siteRouters.length; s++) {
        for (var k = 0; k < siteRouters[s]; k++, i++) {
          routerSite[routers[i].name] = s;
        }
      }
    }

    /// The subnet a LAN link gets: the block its site was given, the next /24
    /// of that block for a further LAN at the same site, then whatever the
    /// brief still has, then a derived one.
    String lanSubnetFor(String routerName) {
      final siteId = routers
          .where((r) => r.name == routerName)
          .firstOrNull
          ?.siteId;
      final statedAtSite = siteSubnetQueues[siteId];
      if (statedAtSite != null && statedAtSite.isNotEmpty) {
        return statedAtSite.removeAt(0);
      }
      final site = routerSite[routerName];
      if (site != null) {
        final last = siteLanLast[site];
        if (last != null) {
          final next = blockAfter(last);
          siteLanLast[site] = next;
          return next;
        }
        final block = siteLanBlock[site];
        if (block != null) {
          siteLanLast[site] = block;
          return block;
        }
      }
      return nextSubnet(false);
    }

    String hostIn(String cidr, int host) {
      final p = cidr.split('/');
      final prefixLen = int.tryParse(p[1]) ?? 24;
      final parts = p[0].split('.').map((s) => int.parse(s)).toList();
      final ip32 =
          (parts[0] << 24) | (parts[1] << 16) | (parts[2] << 8) | parts[3];
      final mask = prefixLen == 0 ? 0 : (0xFFFFFFFF << (32 - prefixLen));
      final net = ip32 & mask;
      final h = net + host;
      return '${(h >> 24) & 255}.${(h >> 16) & 255}.${(h >> 8) & 255}.${h & 255}/$prefixLen';
    }

    // A stated gateway ("gateway 192.168.1.254") is the LAN router
    // address the brief asks for, not the derived .1: hosts and DHCP
    // pools already point at the router row, so fixing the row fixes
    // every default gateway with it. Only honoured inside the LAN
    // subnet it names; a gateway elsewhere is not this LAN's.
    final statedGatewayIp = _rx105.firstMatch(text)?.group(1);
    int gatewayHostFor(String cidr) {
      if (statedGatewayIp == null) return 1;
      final p = cidr.split('/');
      final prefixLen = int.tryParse(p[1]) ?? 24;
      final netParts = p[0].split('.').map(int.tryParse).toList();
      final gwParts = statedGatewayIp.split('.').map(int.tryParse).toList();
      if (netParts.length != 4 || gwParts.length != 4) return 1;
      if (netParts.any((x) => x == null) || gwParts.any((x) => x == null)) {
        return 1;
      }
      int to32(List<int?> xs) =>
          (xs[0]! << 24) | (xs[1]! << 16) | (xs[2]! << 8) | xs[3]!;
      final mask = prefixLen == 0 ? 0 : (0xFFFFFFFF << (32 - prefixLen));
      final network = to32(netParts) & mask;
      final offset = to32(gwParts) - network;
      final usable = prefixLen >= 32 ? 0 : (1 << (32 - prefixLen)) - 2;
      return offset >= 1 && offset <= usable ? offset : 1;
    }

    final addressing = <InterfaceAddr>[];

    // One host cursor per subnet. End devices sharing a subnet keep taking
    // the next free host even when they hang off DIFFERENT switches: the old
    // per-switch restart at .10 handed four PCs of "4 switches, 30 PCs, one
    // VLAN" the same address and the validator blocked the build with a
    // duplicate-IP finding per collision.
    final hostCursors = <String, int>{};
    final designReasons = <String>{};
    void explain(String id, String detail) {
      final lesson = NetDesignKnowledge.byId(id);
      designReasons.add('${lesson?.title ?? id}: $detail');
    }

    int capacity(String cidr) {
      final bits = int.tryParse(cidr.split('/').last) ?? 32;
      return bits < 0 || bits > 30 ? 0 : (1 << (32 - bits)) - 2;
    }

    int prefixForDemand(int required) {
      var prefix = 30;
      while (prefix > 0 && ((1 << (32 - prefix)) - 2) < required) {
        prefix--;
      }
      return prefix;
    }

    // Only an explicit percentage tied to address growth changes the design.
    // Names, percentages about traffic, open questions and unrelated prose do not.
    final growthText = rawText
        .toLowerCase()
        .replaceAllMapped(RegExp('[٠-٩۰-۹]'), (m) {
          final code = m[0]!.codeUnitAt(0);
          return '${code >= 0x6f0 ? code - 0x6f0 : code - 0x660}';
        })
        .replaceAll('٪', '%');
    final growthMatch = RegExp(
      r'(?:reserve|allow|plan for|leave)\s+(\d{1,3})\s*%\s+(?:(?:future|address|host|ip)\s+)*growth\b'
      r'|(?:احتياطي|احجز|اترك|اتركوا)\s+(\d{1,3})\s*%\s+(?:للنمو|للتوسع)',
    ).firstMatch(growthText);
    final noGrowth = RegExp(
      r"\b(?:no|not|never|without|don't|do not)\b[^.,;\n]{0,36}(?:reserve|allow|growth)|(?:بدون|لا|بلا|مو)[^\u060c.\u061b\n]{0,32}(?:نمو|احجز|اترك|احتياطي)",
    ).hasMatch(growthText);
    final pct = growthMatch == null || noGrowth
        ? 0
        : int.tryParse(growthMatch[1] ?? growthMatch[2]!) ?? 0;
    final simpleLan =
        routers.length <= 1 &&
        switches.length <= 1 &&
        vlans.isEmpty &&
        (routers.isEmpty || switches.isNotEmpty || endpoints.length <= 1) &&
        sites == null;
    if (pct > 0 && !simpleLan) {
      explain(
        'growth-headroom',
        'Growth target not applied: identify the LAN or VLAN to reserve space in.',
      );
    }

    final boundLans = <String>{};
    String bindLan(String block) {
      if (boundLans.any((existing) => overlapsCidr(existing, block))) {
        addressConflicts.add(
          '$block overlaps another separately routed LAN. Specify disjoint subnets.',
        );
      }
      boundLans.add(block);
      return block;
    }

    String budgetLan(String cidr, int hosts, {required bool routed}) {
      final extra = simpleLan ? (hosts * pct + 99) ~/ 100 : 0;
      final needed = hosts + extra + (routed ? 1 : 0);
      final available = capacity(cidr);
      final pinned = allStated.any(
        (m) => '${m.group(1)!}/${m.group(2)!}' == cidr,
      );
      if (needed > available && pinned) {
        addressConflicts.add(
          '$cidr has $available usable LAN addresses, but $needed are required ($hosts endpoints, ${routed ? 1 : 0} gateway, $extra reserved). Compare before changing: (1) An aligned /${prefixForDemand(needed)} supplies ${(1 << (32 - prefixForDemand(needed))) - 2} usable addresses; check ownership and overlap first. (2) A separately addressed VLAN keeps this prefix but needs its own nonoverlapping subnet, gateway, VLAN ports and routing. (3) Another switch adds physical ports only, not IP addresses. No option was applied.',
        );
        return bindLan(cidr);
      }
      if (!pinned && (extra > 0 || needed > available)) {
        final prefix = prefixForDemand(needed);
        String? subnet;
        if (prefix >= 24) {
          subnet = '${cidr.split('/').first}/$prefix';
        } else {
          // Allocate each automatically grown LAN as a whole aligned block.
          // Skip overlaps, including routed destinations and high-numbered VLANs.
          final step = 1 << (32 - prefix);
          final occupied = {
            ...usedSubnets,
            for (final v in vlans) _vlanSubnet(v),
          };
          for (final pool in [(0xac100000, 1 << 20), (0x0a000000, 1 << 24)]) {
            for (int n = pool.$1; n + step <= pool.$1 + pool.$2; n += step) {
              final start =
                  '${(n >> 24) & 255}.${(n >> 16) & 255}.${(n >> 8) & 255}.${n & 255}';
              final candidate = '$start/$prefix';
              final blocked = occupied.any(
                (other) =>
                    !other.endsWith('/0') && overlapsCidr(candidate, other),
              );
              if (!blocked) {
                subnet = candidate;
                break;
              }
            }
            if (subnet != null) break;
          }
        }
        if (subnet == null) {
          addressConflicts.add(
            'No disjoint private block of /$prefix remains for $needed addresses.',
          );
          return bindLan(cidr);
        }
        usedSubnets.add(subnet);
        explain(
          extra > 0 ? 'growth-headroom' : 'vlsm-host-budget',
          '$hosts endpoints + ${routed ? 1 : 0} gateway + $extra spare addresses: $subnet.',
        );
        return bindLan(subnet);
      }
      if (extra > 0) {
        explain(
          'growth-headroom',
          'Kept $cidr: $extra spare addresses fit without changing the requested prefix.',
        );
      }
      return bindLan(cidr);
    }

    int takeHost(String subnet, {bool routed = true}) {
      final limit = capacity(subnet);
      final gateway = routed ? gatewayHostFor(subnet) : -1;
      final cursor = hostCursors[subnet] ?? 0;
      if (limit == 0 || cursor >= limit - (routed ? 1 : 0)) {
        addressConflicts.add(
          'No free usable endpoint address remains in $subnet.',
        );
        return 0; // No partial plan is returned: see gate below.
      }
      // Preserve .10 onward for roomy networks, wrap into .1-.9 if needed.
      // Never return network, broadcast, or the configured gateway.
      final first = limit >= 10 ? 10 : 1;
      var i = cursor;
      final gatewayIndex = (gateway - first + limit) % limit;
      if (routed && i >= gatewayIndex) i++;
      hostCursors[subnet] = cursor + 1;
      if (first != 10 || (routed && i != cursor) || first + i > limit) {
        explain(
          'vlsm-host-budget',
          'Endpoints use usable hosts within $subnet; infrastructure addresses are reserved.',
        );
      }
      return (first - 1 + i) % limit + 1;
    }

    bool bothRouters(NetLink l) {
      final aNode = nodes.firstWhere((n) => n.name == l.a);
      final bNode = nodes.firstWhere((n) => n.name == l.b);
      return aNode.type == 'router' && bNode.type == 'router';
    }

    bool routerToSwitch(NetLink l) {
      final aNode = nodes.firstWhere((n) => n.name == l.a);
      final bNode = nodes.firstWhere((n) => n.name == l.b);
      return (aNode.type == 'router' && bNode.type == 'switch') ||
          (aNode.type == 'switch' && bNode.type == 'router');
    }

    // Transit (router-router) subnets are claimed FIRST so the explicit
    // CIDR order (transit /30s first, then LAN /24s) lands correctly.
    for (final l in links.where(bothRouters)) {
      final sub = nextSubnet(true);
      final prefix = int.tryParse(sub.split('/').last) ?? 32;
      if (prefix >= 32) {
        addressConflicts.add('$sub cannot address both ends of a routed link.');
        continue;
      }
      final firstTransitHost = prefix == 31 ? 0 : 1;
      addressing.add(
        InterfaceAddr(
          node: l.a,
          iface: l.aIf,
          ipCidr: hostIn(sub, firstTransitHost),
        ),
      );
      addressing.add(
        InterfaceAddr(
          node: l.b,
          iface: l.bIf,
          ipCidr: hostIn(sub, firstTransitHost + 1),
        ),
      );
    }
    // LAN links: the ROUTER side gets .1 (the PC default gateway).
    // Switches stay layer-2, but every Desktop > IP Configuration device
    // hanging off that switch (pc, server, laptop, printer) gets .10,
    // .11, ... of the same subnet - the sidecar types these into the
    // device's Desktop > IP Configuration. The kind check must match
    // PacketTracerAdapter.autopilotPlan's config_pcs filter
    // (deviceKindOf(type)?.ipConfig), otherwise the plan carries a device
    // with ip 0.0.0.0 and the executor leaves its IPv4 row empty while
    // still typing mask/gateway.
    //
    // Multi-VLAN (router-on-a-stick) plans are addressed per VLAN instead
    // of per link: the router's physical uplink stays unaddressed (it is a
    // trunk), each VLAN gets its own subnet via a sub-interface
    // `<uplink>.<vlan>`, and the endpoints are spread round-robin over the
    // VLANs so every VLAN is populated and testable. VLAN N lives in
    // 192.168.<N>.0/24 (documentation-space, human-explainable).
    for (final l in links.where(routerToSwitch)) {
      final aNode = nodes.firstWhere((n) => n.name == l.a);
      final routerName = aNode.type == 'router' ? l.a : l.b;
      final routerIface = aNode.type == 'router' ? l.aIf : l.bIf;
      final switchName = aNode.type == 'router' ? l.b : l.a;
      // Switches trunked to this one (the router port budget ran out and
      // the layout daisy-chained them) share its LAN: their endpoints are
      // addressed here too, transitively down the daisy chain.
      final switchAndTrunked = <String>[switchName];
      var grew = true;
      while (grew) {
        grew = false;
        for (final e in trunkedFrom.entries) {
          if (switchAndTrunked.contains(e.value) &&
              !switchAndTrunked.contains(e.key)) {
            switchAndTrunked.add(e.key);
            grew = true;
          }
        }
      }
      final endpointsOnSwitch = <(String, String)>[];
      for (final pl in links) {
        final aN = nodes.firstWhere((n) => n.name == pl.a);
        final bN = nodes.firstWhere((n) => n.name == pl.b);
        final aIsEndpoint = deviceKindOf(aN.type)?.ipConfig ?? false;
        final bIsEndpoint = deviceKindOf(bN.type)?.ipConfig ?? false;
        if (!aIsEndpoint && !bIsEndpoint) continue;
        final epName = aIsEndpoint ? pl.a : pl.b;
        final epIf = aIsEndpoint ? pl.aIf : pl.bIf;
        final otherName = aIsEndpoint ? pl.b : pl.a;
        if (!switchAndTrunked.contains(otherName)) continue;
        endpointsOnSwitch.add((epName, epIf));
      }
      if (wantsInterVlan) {
        // Sub-interface addressing: the plan's own InterfaceAddr rows are
        // the single source of truth - the adapter renders the dot1Q block
        // from them and endpointIpConfig finds each PC's gateway here.
        // Which VLAN each endpoint joins: a kind the wording pinned lands
        // in that VLAN's subnet; every other endpoint keeps the round-robin
        // spread (e % vlans.length) so no VLAN is left empty.
        //
        // Every switch keeps its own router uplink, so a SECOND link
        // carrying the same VLAN claims the next free /24 for it instead of
        // repeating 192.168.<v>.0/24 - the repeat put two .1 gateways in
        // one subnet and blocked the build with a duplicate-IP finding per
        // collision. The first claim keeps the documentation-space mapping
        // (VLAN 10 lives in 192.168.10.0/24).
        final endpointVlan = List<int>.filled(endpointsOnSwitch.length, -1);
        for (var e = 0; e < endpointsOnSwitch.length; e++) {
          final type = nodes
              .firstWhere((n) => n.name == endpointsOnSwitch[e].$1)
              .type;
          final pinned = vlanRoles[type];
          endpointVlan[e] = pinned != null && vlans.contains(pinned)
              ? pinned
              : vlans[e % vlans.length];
        }
        for (var i = 0; i < vlans.length; i++) {
          final v = vlans[i];
          final ownerSite =
              routers.firstWhere((r) => r.name == routerName).siteId ?? '';
          final requested =
              vlanSubnetQueues.remove('$ownerSite|vlan $v') ??
              vlanSubnetQueues.remove('|vlan $v');
          final proposedSubnet =
              requested ??
              (claimDerived(_vlanSubnet(v))
                  ? _vlanSubnet(v)
                  : derivedLanSubnet());
          final subnet = budgetLan(
            proposedSubnet,
            endpointVlan.where((id) => id == v).length,
            routed: true,
          );
          addressing.add(
            InterfaceAddr(
              node: routerName,
              iface: '$routerIface.$v',
              ipCidr: hostIn(subnet, gatewayHostFor(subnet)),
            ),
          );
          for (var e = 0; e < endpointsOnSwitch.length; e++) {
            if (endpointVlan[e] != v) continue;
            final (epName, epIf) = endpointsOnSwitch[e];
            addressing.add(
              InterfaceAddr(
                node: epName,
                iface: epIf,
                ipCidr: hostIn(subnet, takeHost(subnet)),
              ),
            );
          }
        }
      } else {
        final sub = budgetLan(
          lanSubnetFor(routerName),
          endpointsOnSwitch.length,
          routed: true,
        );
        addressing.add(
          InterfaceAddr(
            node: routerName,
            iface: routerIface,
            ipCidr: hostIn(sub, gatewayHostFor(sub)),
          ),
        );
        for (final (epName, epIf) in endpointsOnSwitch) {
          addressing.add(
            InterfaceAddr(
              node: epName,
              iface: epIf,
              ipCidr: hostIn(sub, takeHost(sub)),
            ),
          );
        }
      }
    } // A router cabled STRAIGHT to an endpoint - a lab with no switch at all -
    // is a LAN of its own: the router interface takes .1 (the endpoint's
    // default gateway) and the endpoint .10 of that interface's subnet. This
    // is the case the switch-less layout above creates, and without it those
    // endpoints had no address at all, so the build was refused for a reading
    // the plan never wrote down.
    for (final l in links) {
      final aNode = nodes.firstWhere((n) => n.name == l.a);
      final bNode = nodes.firstWhere((n) => n.name == l.b);
      final aIsEndpoint = deviceKindOf(aNode.type)?.ipConfig ?? false;
      final bIsEndpoint = deviceKindOf(bNode.type)?.ipConfig ?? false;
      final routerIsA = aNode.type == 'router' && bIsEndpoint;
      final routerIsB = bNode.type == 'router' && aIsEndpoint;
      if (!routerIsA && !routerIsB) continue;
      final routerName = routerIsA ? l.a : l.b;
      final sub = budgetLan(lanSubnetFor(routerName), 1, routed: true);
      addressing.add(
        InterfaceAddr(
          node: routerName,
          iface: routerIsA ? l.aIf : l.bIf,
          ipCidr: hostIn(sub, gatewayHostFor(sub)),
        ),
      );
      addressing.add(
        InterfaceAddr(
          node: routerIsA ? l.b : l.a,
          iface: routerIsA ? l.bIf : l.aIf,
          ipCidr: hostIn(sub, takeHost(sub)),
        ),
      );
    }

    // A router hanging off a firewall is a routed transit, not a LAN: both
    // ends need addresses or the ASA has no inside interface and the router
    // has no path out.  Addressed from the transit pool AFTER the links
    // above, so explicit CIDRs still land on router-router/LAN links first.
    for (final l in links) {
      final aNode = nodes.firstWhere((n) => n.name == l.a);
      final bNode = nodes.firstWhere((n) => n.name == l.b);
      final routerIsA = aNode.type == 'router' && bNode.type == 'firewall';
      final routerIsB = aNode.type == 'firewall' && bNode.type == 'router';
      if (!routerIsA && !routerIsB) continue;
      final sub = freshTransit();
      addressing.add(
        InterfaceAddr(
          node: routerIsA ? l.a : l.b,
          iface: routerIsA ? l.aIf : l.bIf,
          ipCidr: hostIn(sub, 1),
        ),
      );
      addressing.add(
        InterfaceAddr(
          node: routerIsA ? l.b : l.a,
          iface: routerIsA ? l.bIf : l.aIf,
          ipCidr: hostIn(sub, 2),
        ),
      );
    }

    // A plan with no router at all is still a network: one layer-2 segment
    // (the switches are cabled to each other), so every device on it is
    // addressed in the base subnet.  There is no gateway to point at - the
    // devices reach each other without one - and none is invented.
    if (routers.isEmpty) {
      base = budgetLan(
        base,
        endpoints
            .where((ep) => deviceKindOf(ep.type)?.ipConfig ?? false)
            .length,
        routed: false,
      );
      for (final ep in endpoints) {
        if (!(deviceKindOf(ep.type)?.ipConfig ?? false)) continue;
        addressing.add(
          InterfaceAddr(
            node: ep.name,
            iface: endpointPort(ep.name),
            ipCidr: hostIn(base, takeHost(base, routed: false)),
          ),
        );
      }
    }

    if (addressConflicts.isNotEmpty) {
      final reason = addressConflicts.join(' ');
      return NetworkIntent(
        projectName: projectName,
        notes: [reason],
        assumptions: [reason],
        questions: [
          'Choose a larger subnet for this LAN or split these endpoints into separately addressed VLANs.',
        ],
        planningSource: 'address-capacity-review',
        confidence: 0,
      );
    }

    // EXPLICIT PER-DEVICE ADDRESSES win over the derived ones: "R1 is
    // 10.255.0.1 and R2 is 10.255.0.2", "PC1-PC5 addresses .11-.15 on the R1
    // LAN", "DHCP1-MAIL1 addresses 192.168.10.101-192.168.10.106 in the order
    // listed".  The prefix always comes from a subnet the plan really has -
    // the LAN the named router serves for a shorthand host part - so ".11"
    // becomes 192.168.10.11/24 rather than a /32 of nothing.
    final cidrHits = _rx106.allMatches(text).toList();
    String prefixForIp(String ip, int at) {
      for (final a in addressing) {
        final parts = a.ipCidr.split('/');
        if (parts.length < 2) continue;
        if (sameNetwork(ip, parts[0], int.tryParse(parts[1]) ?? 24)) {
          return parts[1];
        }
      }
      for (var i = cidrHits.length - 1; i >= 0; i--) {
        if (cidrHits[i].start > at) continue;
        return cidrHits[i].group(2)!;
      }
      return '24';
    }

    /// The address a device has on a LAN (never its transit one), so
    /// "the R1 LAN" and "on the R2 LAN" resolve to real subnets.  The
    /// argument may be the label itself or a clause that contains one.
    String? lanAddressOf(String label) {
      final inClause = _rx107.firstMatch(label)?.group(1);
      final router = node(inClause ?? label);
      if (router == null) return null;
      for (final a in addressing) {
        if (a.node != router) continue;
        if (a.iface.toLowerCase().startsWith('s')) continue;
        final transit = links.any(
          (link) =>
              ((link.a == router && link.aIf == a.iface) ||
                  (link.b == router && link.bIf == a.iface)) &&
              routers.any((r) => r.name == link.a) &&
              routers.any((r) => r.name == link.b),
        );
        if (transit) continue;
        return a.ipCidr;
      }
      return null;
    }

    String? completeHost(String short, String? lanCidr) {
      if (!short.startsWith('.')) return short;
      if (lanCidr == null) return null;
      final head = lanCidr.split('/').first;
      final octets = head.split('.');
      if (octets.length != 4) return null;
      return '${octets[0]}.${octets[1]}.${octets[2]}$short';
    }

    /// The run of hosts a shorthand or absolute range describes:
    /// ".11-.15" is five values, "192.168.10.101-192.168.10.106" is six.
    /// A shorthand value has no prefix of its own, so the last octet is the
    /// only thing that can step.
    List<String> hostRange(String first, String last) {
      final absolute = _rx108;
      final a = int.tryParse(first.split('.').last);
      final b = int.tryParse(last.split('.').last);
      if (a == null || b == null || b < a || b - a > 256) return [last];
      final headA = absolute.hasMatch(first)
          ? first.split('.').take(3).join('.')
          : '';
      final headB = absolute.hasMatch(last)
          ? last.split('.').take(3).join('.')
          : '';
      if (headA.isNotEmpty && headB.isNotEmpty && headA != headB) return [last];
      return [for (var n = a; n <= b; n++) headA.isEmpty ? '.$n' : '$headA.$n'];
    }

    /// The devices "PC1-PC5" (a numbered run) or "DHCP1-MAIL1" (the servers
    /// in the order the brief listed them) covers.
    List<String> assignmentTargets(String fromLabel, String toLabel) {
      final from = node(fromLabel);
      final to = node(toLabel);
      if (from == null || to == null) return const [];
      final a = labelRun(from);
      final b = labelRun(to);
      if (a != null && b != null && a.$1 == b.$1 && b.$2 > a.$2) {
        return [
          for (var n = a.$2; n <= b.$2; n++)
            if (node('${a.$1}$n') != null) node('${a.$1}$n')!,
        ];
      }
      final first = nodes.indexWhere((n) => n.name == from);
      final last = nodes.indexWhere((n) => n.name == to);
      if (first < 0 || last < first) return [from];
      return [for (var i = first; i <= last; i++) nodes[i].name];
    }

    final explicitAddrs = <String, String>{};
    void setAddress(String label, String ip, int at, {String? prefix}) {
      final name = node(label) ?? label;
      if (!nodes.any((n) => n.name == name)) return;
      explicitAddrs[name] = '$ip/${prefix ?? prefixForIp(ip, at)}';
    }

    final rangeAssign = _rx109;
    for (final m in rangeAssign.allMatches(text)) {
      final targets = assignmentTargets(m.group(1)!, m.group(2)!);
      if (targets.isEmpty) continue;
      final hint = m.group(5) ?? '';
      final hintCidr = _rx110.firstMatch(hint)?.group(1);
      final lanCidr = hintCidr ?? lanAddressOf(hint);
      final hosts = hostRange(m.group(3)!, m.group(4)!);
      for (var i = 0; i < targets.length; i++) {
        final host = hosts[i < hosts.length ? i : hosts.length - 1];
        final ip = completeHost(host, lanCidr);
        if (ip == null) continue;
        setAddress(targets[i], ip, m.start, prefix: hintCidr?.split('/')[1]);
      }
    }
    final nameIsIp = _rx111;
    for (final m in nameIsIp.allMatches(text)) {
      if (node(m.group(1)!) == null) continue;
      // "R1 ip route 10.0.0.0 ..." is a route statement, not R1's address.
      if (m.group(0)!.toLowerCase().contains('ip route')) continue;
      setAddress(m.group(1)!, m.group(2)!, m.start);
    }
    // Assignment-first forms: "assign pc1 192.168.1.50", "set pc1's ip
    // to 192.168.1.50", "give pc1 192.168.1.50".
    final assignIsIp = _rx112;
    for (final m in assignIsIp.allMatches(text)) {
      if (node(m.group(1)!) == null) continue;
      setAddress(m.group(1)!, m.group(2)!, m.start);
    }
    for (final entry in explicitAddrs.entries) {
      final ip = entry.value.split('/').first;
      final rows = <MapEntry<int, InterfaceAddr>>[
        for (var i = 0; i < addressing.length; i++)
          if (addressing[i].node == entry.key) MapEntry(i, addressing[i]),
      ];
      if (rows.isEmpty) {
        addressing.add(
          InterfaceAddr(
            node: entry.key,
            iface: ifaceOfNode(entry.key),
            ipCidr: entry.value,
          ),
        );
        continue;
      }
      // A router has a row per interface: put the address on the interface
      // whose own subnet it belongs to, so a WAN address never lands on the
      // LAN interface (and the other way round).
      var row = rows.first;
      for (final candidate in rows) {
        final parts = candidate.value.ipCidr.split('/');
        if (parts.length > 1 &&
            sameNetwork(ip, parts[0], int.tryParse(parts[1]) ?? 24)) {
          row = candidate;
          break;
        }
      }
      addressing[row.key] = InterfaceAddr(
        node: row.value.node,
        iface: row.value.iface,
        ipCidr: entry.value,
        ip6Cidr: row.value.ip6Cidr,
      );
    }

    final chosenRouting = resolveRouting(lower);
    if (chosenRouting != null) routing = chosenRouting;

    // SERVER ROLES for the Services tab: "SRV1 is the DHCP and DNS
    // server", "SRV1: dhcp, dns, http". Role words in a sentence with
    // no server name attach to the first server.
    const roleWords = {
      'dhcp': 'dhcp',
      'dhcpv6': 'dhcpv6',
      'dns': 'dns',
      'http': 'http',
      'https': 'http',
      'web': 'http',
      'aaa': 'aaa',
      'radius': 'aaa',
      'email': 'email',
      'mail': 'email',
      'mail server': 'email',
      'ftp': 'ftp',
      'ntp': 'ntp',
      'tftp': 'tftp',
      'syslog': 'syslog',
      'iot': 'iot',
      'prp': 'prp',
      'snmp': 'snmp',
      'vm management': 'vm',
      'vm': 'vm',
      'cme': 'cme',
      'callmanager': 'cme',
      'call manager': 'cme',
      'voice': 'cme',
      'tacacs': 'aaa',
      'tacacs+': 'aaa',
    };
    final roles = <String, List<String>>{};
    final serviceRules = <String, Map<String, dynamic>>{};
    Map<String, dynamic> rulesFor(String name) =>
        serviceRules.putIfAbsent(name, () => <String, dynamic>{});

    /// Every device's address, for the requests that name a node that way:
    /// "DNS server 192.168.10.102" is a statement about DNS1.
    final addressOwner = <String, String>{
      for (final a in addressing)
        if (a.ipCidr.split('/').first != '0.0.0.0')
          a.ipCidr.split('/').first: a.node,
    };

    /// The server a request is about: the last one named before it.  A brief
    /// that lists its servers by name writes one service sentence per
    /// server ("DNS1: web.lab.test -> 192.168.10.103"), and ownership has to
    /// follow the sentence - matching only the matched words sent every
    /// record and every account to whichever server came first.
    String? ownerBefore(int at) {
      var end = -1;
      String? name;
      for (final s in servers) {
        for (final m in RegExp(
          '\\b${RegExp.escape(s.name)}\\b',
          caseSensitive: false,
        ).allMatches(text.substring(0, at))) {
          if (m.end > end) {
            end = m.end;
            name = s.name;
          }
        }
      }
      return name;
    }

    String ruleOwner(String fragment, [int? at]) {
      final before = at == null ? null : ownerBefore(at);
      if (before != null) return before;
      final named = servers
          .where((s) => fragment.contains(s.name.toLowerCase()))
          .map((s) => s.name)
          .toList();
      return named.isNotEmpty ? named.first : servers.first.name;
    }

    /// The server a LOGIN belongs to.
    ///
    /// A credential names no device, so [ruleOwner] would hand it to whichever
    /// server came first - and once roles are spread across servers that is
    /// the wrong one: "for the AAA server clinet name admin password 123"
    /// would configure the account on the DHCP server and leave AAA with an
    /// empty Services tab.  The service word nearest in front of the
    /// credential decides, exactly like a record or a pool does.
    ///
    /// [whole] is the text the credential was found in and [at] its offset,
    /// because the deciding words sit OUTSIDE the matched phrase.
    String credentialOwner(String whole, int at) {
      final before = ownerBefore(at);
      if (before != null) return before;
      // Only the words next to the credential count as naming it, so a server
      // named somewhere else in the brief does not steal the account.
      final from = at - 60 < 0 ? 0 : at - 60;
      final to = at + 60 > whole.length ? whole.length : at + 60;
      final window = whole.substring(from, to);
      final named = servers
          .where((s) => window.contains(s.name.toLowerCase()))
          .map((s) => s.name)
          .toList();
      if (named.isNotEmpty) return named.first;
      // The service word NEAREST in front of the credential is the one it
      // configures, so "…for the AAA server … password 123" is AAA's account
      // even when DHCP was mentioned earlier in the same sentence.
      final lead = whole.substring(0, at < 0 ? 0 : at);
      var bestAt = -1;
      String? wanted;
      for (final entry in roleWords.entries) {
        final atWord = lead.lastIndexOf(entry.key);
        if (atWord > bestAt) {
          bestAt = atWord;
          wanted = entry.value;
        }
      }
      if (wanted != null) {
        final owner = servers
            .map((s) => s.name)
            .where((name) => roles[name]?.contains(wanted) ?? false)
            .firstOrNull;
        if (owner != null) return owner;
      }
      return servers.first.name;
    }

    /// A service a named node already owns, so a bare mention of the word
    /// elsewhere cannot hand it to whichever server happens to be first.
    ///
    /// Two ways a node claims one: by its own NAME ("DNS1" in the device
    /// list is the DNS server) and by its ADDRESS ("DNS server
    /// 192.168.10.102" is a statement about DNS1).  The first also stops a
    /// role word being read out of a device label: in "...six Server-PT
    /// devices: DHCP1, DNS1, WEB1, AAA1, FTP1 and MAIL1" the words DHCP, DNS,
    /// WEB, AAA and FTP are part of the names, not six requests - which is
    /// how every server ended up with every role and DHCP1 also ran DNS.
    final roleByName = <String, String>{
      'DHCP': 'dhcp',
      'DHCPV6': 'dhcpv6',
      'DNS': 'dns',
      'WEB': 'http',
      'HTTP': 'http',
      'AAA': 'aaa',
      'TACACS': 'aaa',
      'RADIUS': 'aaa',
      'FTP': 'ftp',
      'MAIL': 'email',
      'EMAIL': 'email',
      'SMTP': 'email',
      'NTP': 'ntp',
      'TFTP': 'tftp',
      'SNMP': 'snmp',
      'SYSLOG': 'syslog',
    };
    final claimedElsewhere = <String, String>{};
    for (final s in servers) {
      final role = roleByName[s.name.replaceAll(_rx113, '').toUpperCase()];
      if (role != null) claimedElsewhere[role] ??= s.name;
    }
    for (final m in _rx114.allMatches(text)) {
      final owner = addressOwner[m.group(2)!];
      if (owner == null) continue;
      if (!servers.any((s) => s.name == owner)) continue;
      for (final entry in roleWords.entries) {
        if (!m.group(0)!.toLowerCase().contains(entry.key)) continue;
        claimedElsewhere[entry.value] = owner;
        final owned = roles.putIfAbsent(owner, () => []);
        if (!owned.contains(entry.value)) owned.add(entry.value);
      }
    }

    if (servers.isNotEmpty) {
      for (final fragment in _rx115.allMatches(text.toLowerCase())) {
        final frag = fragment.group(0)!;
        final site = scopeReader.siteAt(fragment.start);
        final siteServers = site == null
            ? servers
            : servers.where((s) => s.siteId == site).toList();
        if (site != null && siteServers.isEmpty) continue;
        // Collect the roles in the order they were *said*, not in map order:
        // "1 server is dhcp and the other is AAA" must give dhcp the first
        // server and AAA the second.
        final hits = <(int, String, String)>[]; // position, word, role
        roleWords.forEach((word, role) {
          if (role == 'dhcp' && BriefSlotPipeline.routerDhcpRequested(text)) {
            return;
          }
          final at = frag.indexOf(word);
          if (at >= 0) hits.add((at, word, role));
        });
        if (hits.isEmpty) continue;
        hits.sort((a, b) => a.$1.compareTo(b.$1));
        final nameAt = <int, String>{}; // position -> server
        for (final s in servers) {
          for (final m in RegExp(
            '\\b${RegExp.escape(s.name)}\\b',
            caseSensitive: false,
          ).allMatches(frag)) {
            nameAt[m.start] = s.name;
          }
        }
        if (nameAt.isEmpty) {
          // No server was named, so the wording decides. "the other",
          // "one ... the other", "server 2" all mean the roles are spread
          // across servers. Without this, every role landed on the first
          // server and the rest were left with an empty Services tab - the
          // reported bug: "both servers has the AAA service tab empty".
          // Does a number sit immediately in front of one of these role
          // words? "1 dhcp server" is one server running DHCP; "a dhcp server"
          // names a role without saying how many boxes there are.
          final numbered = hits.any(
            (hit) => _rx116.hasMatch(frag.substring(0, hit.$1)),
          );
          final found = <String>[];
          for (final hit in hits) {
            if (!found.contains(hit.$3)) found.add(hit.$3);
          }
          final distributes =
              _rx117.hasMatch(frag) ||
              // A number in front of a role IS the number of servers that run
              // it, so "3 servers (1 dhcp server and 1 AAA server)" asks for
              // exactly what "the other is AAA" asks for - it just counts it.
              // Without this every role landed on the first server and the
              // second one stayed with an empty Services tab.
              numbered ||
              // "Server farm with 8 servers: DHCP, DNS, web..." - a count of
              // servers followed by a colon, then several roles, reads as
              // "spread these roles over those servers". Without this the
              // colon-list shape fell through and every role landed on the
              // first box, leaving SRV2+ with empty Services tabs.
              _rx118.hasMatch(frag);
          final free = siteServers
              .map((s) => s.name)
              .where((name) => !(roles[name]?.isNotEmpty ?? false))
              .toList();
          if (distributes && found.length > 1) {
            if (free.length >= found.length) {
              // One role per server, in the order they were said.
              for (var i = 0; i < found.length; i++) {
                final target = free[i];
                roles.putIfAbsent(target, () => []);
                if (!roles[target]!.contains(found[i])) {
                  roles[target]!.add(found[i]);
                }
              }
              continue;
            }
            // More roles than free servers: spread them round-robin, so
            // "8 servers: one DHCP, one DNS, one web, one mail, one FTP, one
            // AAA, one syslog and NTP, one CME" gives every server a role
            // instead of piling all nine onto the first box (which was the
            // old reading - the built file then shipped seven empty server
            // panels and one server doing everything).
            for (var i = 0; i < found.length; i++) {
              final target = free.isEmpty
                  ? siteServers.first.name
                  : free[i % free.length];
              roles.putIfAbsent(target, () => []);
              if (!roles[target]!.contains(found[i])) {
                roles[target]!.add(found[i]);
              }
            }
            continue;
          }
          for (final role in found) {
            // A role a node already owns by name or address keeps that node
            // even when the sentence names nobody: "…and the DNS address on
            // every endpoint" is not a request for the DHCP server to serve
            // DNS.
            //
            // A NUMBERED role that reached this branch took the next free
            // server instead of the first. A role list is comma-separated, so
            // "3 servers (1 DHCP server, 1 AAA server, 1 DNS+HTTP server)"
            // arrives as three fragments of one role each: there was nothing
            // to spread INSIDE a fragment, and all three fell through to
            // servers.first - which put DHCP and AAA on the same box and left
            // the brief's "1 AAA server" unfulfilled. The number in front of
            // the role is the statement that these are DIFFERENT servers, so
            // each numbered fragment takes its own.
            final claimed = claimedElsewhere[role];
            String target;
            if (claimed != null) {
              target = claimed;
            } else if (numbered && free.isNotEmpty) {
              // A NUMBERED role that reached this branch takes the next free
              // server instead of the first. A role list is comma-separated,
              // so "3 servers (1 DHCP server, 1 AAA server, 1 DNS+HTTP
              // server)" arrives as three fragments of one role each: there
              // was nothing to spread INSIDE a fragment, and all three fell
              // through to servers.first - which put DHCP and AAA on the same
              // box and left the brief's "1 AAA server" unfulfilled. The
              // number is the statement that these are DIFFERENT servers.
              target = free.removeAt(0);
            } else {
              // A role that some server ALREADY runs stays there. A brief
              // names the role once to spread it and again to configure it -
              // "1 AAA server ... and set up AAA with the client name admin" -
              // and the second mention, in a fragment of its own, used to land
              // on servers.first and put AAA on the DHCP box as well.
              final holder = siteServers
                  .map((s) => s.name)
                  .where((name) => roles[name]?.contains(role) ?? false)
                  .firstOrNull;
              target = holder ?? siteServers.first.name;
            }
            final owned = roles.putIfAbsent(target, () => []);
            if (!owned.contains(role)) owned.add(role);
          }
          continue;
        }
        // A named server owns the role words nearest to its own name, which
        // is what makes one service sentence per server work ("DNS1: a
        // record; WEB1: enable HTTP and HTTPS") even when the brief runs the
        // sentences together without a sentence break.
        final names = nameAt.keys.toList()..sort();
        for (final hit in hits) {
          // A role word that is part of a device label is not a request:
          // "DHCP1" in the device list does not ask six servers for DHCP.
          final insideLabel = names.any(
            (n) => n <= hit.$1 && n + nameAt[n]!.length > hit.$1,
          );
          if (insideLabel) continue;
          // The server nearest in front of the word is the one it is about,
          // unless the sentence names one right after it: "DHCP on SRV1,
          // DNS on SRV2" is a binding per clause. Reading only backwards
          // made every clause after the first belong to the previous server,
          // so a nine-service list arrived rotated by one (SRV1 running DNS,
          // SRV9 unconfigured) even though every binding was explicit.
          var closest = '';
          for (final n in names) {
            if (n <= hit.$1) closest = nameAt[n]!;
          }
          final after = _ownerAfterRole(frag, hit.$1 + hit.$2.length, nameAt);
          if (after != null) closest = after;
          // A role another node owns by name or by address does not also
          // belong to the server nearest this word.
          final owner = claimedElsewhere[hit.$3];
          if (owner != null && closest.isNotEmpty && owner != closest) {
            continue;
          }
          final target =
              owner ?? (closest.isNotEmpty ? closest : nameAt[names.first]!);
          final owned = roles.putIfAbsent(target, () => []);
          if (!owned.contains(hit.$3)) owned.add(hit.$3);
        }
      }

      // A server whose NAME says what it runs owns that service even when
      // the brief never repeats it: a plan that lists "DNS1, WEB1" and says
      // nothing else still has to configure DNS on DNS1 and HTTP on WEB1,
      // or those devices are placed with an empty Services tab.
      for (final s in servers) {
        final role = roleByName[s.name.replaceAll(_rx113, '').toUpperCase()];
        if (role == null) continue;
        final owned = roles.putIfAbsent(s.name, () => []);
        if (!owned.contains(role)) owned.add(role);
      }

      // Common service rules are intentionally small and deterministic. They
      // are only extracted when the request supplies the value; the adapter
      // still derives safe defaults for a service that only says "enable".
      final recordsByServer = <String, List<Map<String, String>>>{};
      final recordPatterns = [_rx119, _rx120];
      for (final pattern in recordPatterns) {
        for (final match in pattern.allMatches(text)) {
          final owner = ruleOwner(match.group(0)!.toLowerCase(), match.start);
          final name = match.group(1)!;
          final address = match.group(2)!;
          final rows = recordsByServer.putIfAbsent(owner, () => []);
          if (!rows.any((row) => row['name'] == name)) {
            rows.add({'name': name, 'address': address});
          }
        }
      }
      for (final entry in recordsByServer.entries) {
        rulesFor(entry.key)['dns'] = {'records': entry.value};
      }

      // "WEB1: enable HTTP and HTTPS" - PT's HTTP panel is the only place an
      // HTTPS requirement can live, so the word becomes that panel's flag
      // instead of being dropped as an unknown parameter.
      if (_rx121.hasMatch(text)) {
        for (final name
            in servers
                .where((s) => roles[s.name]?.contains('http') ?? false)
                .map((s) => s.name)) {
          rulesFor(name)['http'] = {
            ...((rulesFor(name)['http'] as Map?) ?? const {}),
            'https': true,
          };
        }
      }

      // "Configure DHCP1 with named pools for both LANs, using each LAN's .1
      // gateway and DNS server 192.168.10.102. Start the R1 LAN pool at
      // 192.168.10.150 and the R2 LAN pool at 192.168.20.100, with 40 leases
      // each."  The builder reads pools out of serviceRules and nothing
      // else, so a pool that is only implied never reaches the DHCP tab. The
      // gateway and the mask come from the LAN the named router really
      // serves, not from a guess.
      final dhcpOwners = servers
          .where((s) => roles[s.name]?.contains('dhcp') ?? false)
          .map((s) => s.name)
          .toList();
      if (dhcpOwners.isNotEmpty) {
        final statedDns = _rx122.firstMatch(text)?.group(1);
        String? dnsNode;
        for (final s in servers) {
          if (!(roles[s.name]?.contains('dns') ?? false)) continue;
          for (final entry in addressOwner.entries) {
            if (entry.value != s.name) continue;
            dnsNode = entry.key;
            break;
          }
          if (dnsNode != null) break;
        }
        final leases = _rx123.firstMatch(text)?.group(1);
        final leaseDays = _rx124.firstMatch(text)?.group(1);
        final pools = <Map<String, String>>[];
        void addPool(String label, String start, String? end) {
          final lan = lanAddressOf(label);
          if (lan == null) return;
          final parts = lan.split('/');
          final pool = <String, String>{
            'poolName': '${label.toUpperCase()}_LAN',
            'gateway': parts.first,
            'dnsServer': statedDns ?? dnsNode ?? parts.first,
            'startIp': start,
            'mask': prefixToMask(parts.length > 1 ? parts[1] : '24'),
            'maxUsers': leases ?? '50',
          };
          if (end != null) pool['endIp'] = end;
          if (leaseDays != null) pool['leaseDays'] = leaseDays;
          pools.add(pool);
        }

        for (final m in _rx125.allMatches(text)) {
          addPool(m.group(1)!, m.group(2)!, m.group(3));
        }
        // Reversed order: "DHCP pool for the R1 LAN from ... to ...".
        for (final m in _rx126.allMatches(text)) {
          addPool(
            m.group(1)!,
            m.group(2) ?? m.group(4)!,
            m.group(3) ?? m.group(5),
          );
        }
        if (pools.isNotEmpty) {
          final owner = dhcpOwners.first;
          rulesFor(owner)['dhcp'] = {
            ...((rulesFor(owner)['dhcp'] as Map?) ?? const {}),
            'pools': pools,
          };
        }
      }

      final credentialsByServer = <String, List<Map<String, String>>>{};
      for (final match in readCredentials(text)) {
        final owner = credentialOwner(text.toLowerCase(), match.at);
        final rows = credentialsByServer.putIfAbsent(owner, () => []);
        if (!rows.any((row) => row['username'] == match.username)) {
          rows.add({'username': match.username, 'password': match.password});
        }
      }
      final domainMatch = _rx127.firstMatch(text);
      for (final entry in credentialsByServer.entries) {
        final rules = rulesFor(entry.key);
        final users = entry.value;
        for (final role in const ['aaa', 'email', 'ftp']) {
          if (roles[entry.key]?.contains(role) ?? false) {
            rules[role] = {
              ...((rules[role] as Map?) ?? const {}),
              'users': users,
              if (domainMatch != null && role == 'email')
                'domain': domainMatch.group(1),
            };
          }
        }
      }
      // attach roles to the server nodes (NetNode is immutable)
      for (var i = 0; i < nodes.length; i++) {
        final n = nodes[i];
        if (n.type == 'server' && (roles[n.name]?.isNotEmpty ?? false)) {
          nodes[i] = NetNode(
            name: n.name,
            type: n.type,
            model: n.model,
            exactModel: n.exactModel,
            modules: n.modules,
            variantKey: n.variantKey,
            mgmtIp: n.mgmtIp,
            siteId: n.siteId,
            services: roles[n.name]!,
            serviceRules: serviceRules[n.name] ?? const {},
          );
        }
      }
    }

    // Router DHCP owns IOS pools; clients request DHCP rather than receiving
    // invented static assignments. Pool generation stays in PlanConfigComposer
    // and derives its subnet/gateway from the router's actual LAN rows.
    if (BriefSlotPipeline.routerDhcpRequested(text) && routers.isNotEmpty) {
      final ownerMatch = _rx128.firstMatch(text);
      final ownerName = ownerMatch?.group(1) ?? ownerMatch?.group(2);
      final owners = ownerName == null
          ? routers
          : routers.where(
              (r) => r.name.toLowerCase() == ownerName.toLowerCase(),
            );
      for (final owner in owners) {
        final index = nodes.indexWhere((n) => n.name == owner.name);
        final current = nodes[index];
        nodes[index] = NetNode.fromJson({
          ...current.toJson(),
          'services': {...current.services, 'dhcp'}.toList(),
          'serviceRules': {
            ...current.serviceRules,
            'dhcp': {
              ...((current.serviceRules['dhcp'] as Map?) ?? const {}),
              'mode': 'server',
            },
          },
        });
      }
      final clients = nodes
          .where((n) => const {'pc', 'laptop'}.contains(n.type))
          .toList();
      for (final client in clients) {
        final index = nodes.indexWhere((n) => n.name == client.name);
        nodes[index] = NetNode.fromJson({
          ...client.toJson(),
          'serviceRules': {
            ...client.serviceRules,
            'addressing': {'mode': 'dhcp'},
          },
        });
      }
      final clientNames = clients.map((n) => n.name).toSet();
      addressing.removeWhere((a) => clientNames.contains(a.node));
    }

    // WIRELESS RULES: "an AP with SSID CORP and WEP key 1234567890" -
    // attach the SSID/WEP/WPA phrase to the first AP or wireless router so
    // the builder can write the wireless ENGINE blocks (pkt_builder's
    // _wireless_elements).
    final wirelessDevices = nodes
        .where(
          (n) =>
              n.type == 'wireless' ||
              n.type == 'wireless-router' ||
              n.type == 'ap',
        )
        .toList();
    if (wirelessDevices.isNotEmpty) {
      final ssidMatch = _rx138.firstMatch(text);
      final ssid = ssidMatch == null ? null : (ssidMatch.group(2) ?? '').trim();
      final wepMatch = _rx129.firstMatch(text);
      final wantsWpa2 =
          lower.contains('wpa2') ||
          lower.contains('wpa') ||
          lower.contains('wpa3');
      if (ssidMatch != null || wepMatch != null || wantsWpa2) {
        final rule = <String, dynamic>{
          if (ssidMatch != null) 'ssid': ssid,
          if (wepMatch != null) 'wep': wepMatch.group(1),
          if (wantsWpa2) 'wpa2': true,
          if (lower.contains('hidden') || lower.contains('hide ssid'))
            'broadcast': false,
        };
        if (rule.isNotEmpty) {
          final idx = nodes.indexOf(wirelessDevices.first);
          final n = nodes[idx];
          nodes[idx] = NetNode(
            name: n.name,
            type: n.type,
            model: n.model,
            exactModel: n.exactModel,
            modules: n.modules,
            variantKey: n.variantKey,
            mgmtIp: n.mgmtIp,
            siteId: n.siteId,
            services: n.services,
            serviceRules: {...n.serviceRules, 'wireless': rule},
          );
        }
      }
    }

    // IPv6 dual-stack: when the brief mentions IPv6, every router
    // interface gets an address derived from its IPv4 subnet octet inside
    // 2001:db8:<vlan>::/64 (documentation space), with SLAAC serving the
    // endpoints - the same shape the adapter renders into IOS.
    //
    // This runs ABOVE the security return below, not after it. It used to sit
    // at the end of the plain path, so a brief that asked for IPv6 and any
    // control at all ("2 routers and 4 pcs with ipv6 and ipsec vpn
    // pre-shared key Key9", "ipv6 with ssh") returned from the security block
    // first and silently lost every IPv6 address. One pass, above both.
    final wantsV6 = lower.contains('ipv6') || lower.contains('dual stack');
    if (wantsV6) {
      final v6Addressing = <InterfaceAddr>[];
      var v6Net = 1;
      for (final a in addressing) {
        final owner = nodes.firstWhere(
          (n) => n.name == a.node,
          orElse: () => const NetNode(name: '', type: ''),
        );
        String? v6;
        if (owner.type == 'router' || owner.type == 'firewall') {
          v6 =
              '2001:db8:$v6Net::${hostIn(a.ipCidr, 1).split('/').first.split('.').last}/64';
          v6Net++;
        }
        v6Addressing.add(
          InterfaceAddr(
            node: a.node,
            iface: a.iface,
            ipCidr: a.ipCidr,
            ip6Cidr: v6,
          ),
        );
      }
      addressing
        ..clear()
        ..addAll(v6Addressing);
    }

    // Typed per-device config the brief states explicitly (interface
    // actions, routing parameters, wireless profiles). Empty lists keep
    // today's derived rendering byte-identical.
    final typed = _typedConfigsFromBrief(
      text: text,
      nodes: nodes,
      addressing: addressing,
      routing: routing,
    );

    // SECURITY INTENT for the generic path: the security-lab profile above
    // fills SecurityIntent, but a plain brief ("build this network with an
    // AAA server (radius) and a firewall") also asked for controls - and
    // without this block its AAA stopped at the server tab while the router
    // was never pointed at the server.
    final hasAaaWord = _mentionsControl(lower, ['aaa', 'tacacs', 'radius']);
    final aaaServers = nodes
        .where((n) => n.type == 'server' && n.services.contains('aaa'))
        .toList();
    String? aaaServerName;
    if (aaaServers.isNotEmpty) {
      aaaServerName = aaaServers.first.name;
    } else if (hasAaaWord && servers.isNotEmpty) {
      // The role parser above only binds 'aaa' to a server when the wording
      // let it; a brief that names AAA without a server role wins a role on
      // the first server so the control is actually buildable.
      final first = nodes.firstWhere((n) => n.name == servers.first.name);
      final idx = nodes.indexWhere((n) => n.name == first.name);
      final newServices = [
        ...first.services,
        if (!first.services.contains('aaa')) 'aaa',
      ];
      nodes[idx] = NetNode(
        name: first.name,
        type: first.type,
        model: first.model,
        exactModel: first.exactModel,
        modules: first.modules,
        variantKey: first.variantKey,
        mgmtIp: first.mgmtIp,
        siteId: first.siteId,
        services: newServices,
        serviceRules: first.serviceRules,
      );
      aaaServerName = first.name;
    }
    final wantsPortSecurity = _mentionsControl(lower, [
      'port security',
      'port-security',
      'sticky mac',
    ]);
    final wantsSnooping = _mentionsControl(lower, [
      'dhcp snooping',
      'rogue dhcp',
      'fake dhcp',
    ]);
    final telnetPositive = _mentionsControl(lower, ['telnet', 'vty']);
    // AAA implies VTY login control only when the brief never mentions
    // telnet at all: an explicit "no telnet, use aaa" must not resurrect
    // telnet through the AAA door.
    final telnetMentioned = _rx130.hasMatch(lower);
    final wantsTelnet =
        telnetPositive ||
        (hasAaaWord && !telnetMentioned); // AAA = vty/login control
    // "use both ssh and telnet": both positively asked for, so the usual
    // ssh-replaces-telnet default does not apply.
    final telnetAllowedWithSsh = telnetPositive && _rx131.hasMatch(lower);
    // "use SSH instead of telnet", "ssh access", "configure ssh" - the
    // secure variant of remote access.
    final wantsSsh = _mentionsControl(lower, ['ssh']);
    final etherProto =
        _mentionsControl(lower, ['pagp']) && !_mentionsControl(lower, ['lacp'])
        ? 'pagp'
        : 'lacp';
    final wantsHsrp = _mentionsControl(lower, [
      'hsrp',
      'vrrp',
      'glbp',
      'redundant gateways',
      'gateway redundancy',
    ]);
    final hsrpIp = _rx132.firstMatch(lower)?.group(1);
    final wantsSpanningTree = _mentionsControl(lower, [
      'spanning-tree',
      'spanning tree',
      'rapid-pvst',
      'root bridge',
      'primary root',
    ]);
    // Read from the original text: a secret's case must survive.
    final wantsEnableSecret = _rx11.firstMatch(text)?.group(1);
    final protocol =
        _mentionsControl(lower, ['radius']) &&
            !_mentionsControl(lower, ['tacacs'])
        ? 'radius'
        : 'tacacs+';
    // A tunnel the brief asked for belongs IN the plan even when the brief
    // counted its own devices. "two sites, 2 routers, 2 switches and 8 pcs
    // each, site-to-site ipsec vpn with pre-shared key LabKey1 and ospf"
    // states its own counts, so it is not the security-lab profile and came
    // through this path - and this path never set ipsecVpn at all: the user
    // asked for a VPN and the plan, the config and the checklist said nothing
    // about one.
    final wantsIpsec = _mentionsControl(lower, [
      'ipsec',
      'site-to-site',
      'site to site',
      'vpn',
      'tunnel',
    ]);
    // The tunnel's two ends and the networks it protects are read off the
    // plan that was just built: the routers sharing the WAN link are the
    // peers, and the LAN behind each of them is what it protects. A brief
    // that names the tunnel but not its addresses ("ipsec vpn with
    // pre-shared key LabKey1") still describes a real one.
    final tunnel = _tunnelEnds(
      nodes: nodes,
      links: links,
      addressing: addressing,
    );
    final wantsExtendedAcl =
        _mentionsControl(lower, ['extended acl', 'acl', 'access-list']) ||
        (_mentionsControl(lower, ['block']) && lower.contains('branch'));
    // The shared secret is resolved by [resolveAaaKey] below, once the account
    // it may fall back to is known.
    if (hasAaaWord ||
        wantsPortSecurity ||
        wantsSnooping ||
        wantsTelnet ||
        wantsSsh ||
        wantsEtherChannel ||
        wantsHsrp ||
        wantsSpanningTree ||
        wantsInterVlan ||
        wantsIpsec ||
        wantsExtendedAcl ||
        wantsEnableSecret != null) {
      // The account the brief supplies for AAA, taken off the server it was
      // written against.  Without this the server's Services tab carried the
      // account while the router kept `aaaUsername == null`, so the plan both
      // configured a login it could not name and was reported as missing
      // credentials it actually had.
      Credential? aaaAccount;
      if (aaaServerName != null) {
        final users = ((serviceRules[aaaServerName]?['aaa'] as Map?)?['users']);
        if (users is List && users.isNotEmpty) {
          final first = users.first;
          if (first is Map && first['username'] is String) {
            final name = (first['username']! as String).trim();
            if (name.isNotEmpty) {
              final secret = (first['password'] ?? '').toString().trim();
              aaaAccount = Credential(name, secret, 0, 'aaa $name');
            }
          }
        }
      }
      // A brief that states an account anywhere has supplied it, even when the
      // server row was not the place the older pattern looked. This is what
      // stops "server with name ibrahim and password X" from becoming a
      // placeholder account called admin.
      aaaAccount ??= readCredentials(text).firstOrNull;
      final security = SecurityIntent(
        portSecurity: wantsPortSecurity,
        dhcpSnooping: wantsSnooping,
        aaa: hasAaaWord,
        aaaProtocol: protocol,
        aaaServer: aaaServerName,
        // The first router is the authenticating device; a single-router
        // plan makes this unambiguous, and multi-router briefs that care
        // name the router in the security-lab profile instead.  A routerless
        // brief ("a TACACS+ server for authentication") keeps the server
        // side buildable and leaves the client router for later.
        aaaRouter: routers.isNotEmpty ? routers.first.name : null,
        // The account and the shared key are different secrets.  The key is
        // only what the brief states: "using the same shared key on the
        // server and router" says the two ends agree and never says what it
        // is, and the adapters' documented default (cisco) is used for that
        // rather than typing a value the user did not give.
        aaaUsername: aaaAccount?.username,
        aaaAccountPassword: (aaaAccount?.password.isEmpty ?? true)
            ? null
            : aaaAccount!.password,
        // The account and the shared key are different secrets. A brief that
        // names a key but gives no value has left it unsaid - the adapters'
        // documented lab default stands rather than a value the user never
        // gave. A brief that never mentions a key is the ordinary
        // single-secret lab case, where the account password is the secret.
        aaaPassword: resolveAaaKey(text, aaaAccount),
        telnet: wantsTelnet && (!wantsSsh || telnetAllowedWithSsh),
        extendedAcl: wantsExtendedAcl,
        ssh: wantsSsh,
        etherChannel: wantsEtherChannel,
        etherChannelProtocol: etherProto,
        hsrp: wantsHsrp,
        hsrpVirtualIp: hsrpIp,
        spanningTree: wantsSpanningTree,
        interVlanRouting: wantsInterVlan,
        ipsecVpn: wantsIpsec,
        vpnPeerA: tunnel.peerA,
        vpnPeerB: tunnel.peerB,
        // Both ends must agree, so the algorithms are explicit here rather
        // than left to each side's fallback; the brief overrides them when it
        // names 3des or md5.
        vpnEncryption: _mentionsControl(lower, ['3des']) ? '3des' : 'aes',
        vpnHash: _mentionsControl(lower, ['md5']) ? 'md5' : 'sha',
        // Only what the brief states: a tunnel asked for without a key is
        // staged and reported, never keyed with a value nobody gave.
        vpnPreSharedKey: wantsIpsec ? _preSharedKeyIn(text) : null,
        vpnLocalNetwork: tunnel.local,
        vpnRemoteNetwork: tunnel.remote,
        enableSecret: wantsEnableSecret,
      );
      return NetworkIntent(
        projectName: projectName.isEmpty ? 'net1' : projectName,
        nodes: nodes,
        links: links,
        addressing: addressing,
        vlans: vlans,
        routing: routing,
        notes: [
          'parsed offline from: ${redactSecrets(rawText)}',
          'base $base',
          'router model $routerModel, switch model $switchModel (best-fit; say "use 4331" to override)',
          if (shapeAssumptions.isNotEmpty)
            'layout: ${shape == 'bus' ? 'backbone' : shape}',
        ],
        assumptions: [
          ..._structureAssumptions(lower, text),
          ...shapeAssumptions,
          ...designReasons,
          if (lower.contains('scanner'))
            'Packet Tracer has no scanner device, so the scanner(s) asked '
                'for were placed as printer(s) — say so if that substitution '
                'is wrong.',
          ..._genericAssumptions(
            switches: switches,
            perSite: perSite,
            sites: sites,
            wantsSerialWan: wantsSerialWan,
            kindCounts: kindCounts,
          ),
          if (hasAaaWord)
            'AAA runs $protocol: ${aaaServerName ?? 'the first server'} holds the accounts${routers.isNotEmpty ? ' and ${routers.first.name} authenticates logins against it' : ''}. Supply the shared key in the request to pin it on both ends (default: cisco).',
          if (wantsInterVlan)
            'Inter-VLAN routing: ${routers.first.name} routes between the VLANs through one dot1Q trunk interface (router-on-a-stick); PC gateways point at the matching sub-interface address.',
          if (wantsIpsec && tunnel.peerA != null)
            'Site-to-site IPsec between ${tunnel.peerA} and ${tunnel.peerB}, '
                'protecting ${tunnel.local} and ${tunnel.remote}; '
                '${_preSharedKeyIn(text) == null ? 'no pre-shared key was stated, so the tunnel is staged and cannot establish until one is given' : 'the stated pre-shared key is used on both ends'}.',
          if (wantsEtherChannel && switches.length >= 2)
            'EtherChannel: ${switches[0].name} and ${switches[1].name} bundle two ports facing each other with $etherProto (channel-group 1); give them matching member ports so the bundle forms.',
          if (wantsHsrp && hsrpIp == null)
            'HSRP was requested without a virtual gateway IP; the plan uses .254 of the LAN subnet - say "HSRP 192.168.1.254" to override.',
        ],
        questions: _briefQuestions(lower),
        confidence: localConfidence,
        planningSource: 'local',
        security: security,
        interfaces: typed.interfaces,
        routingInstances: typed.routingInstances,
        wirelessProfiles: typed.wirelessProfiles,
        natRules: typed.natRules,
      );
    }

    return NetworkIntent(
      projectName: projectName.isEmpty ? 'net1' : projectName,
      nodes: nodes,
      links: links,
      addressing: addressing,
      vlans: vlans,
      routing: routing,
      notes: [
        'parsed offline from: ${redactSecrets(rawText)}',
        'base $base',
        'router model $routerModel, switch model $switchModel (best-fit; say "use 4331" to override)',
        if (shapeAssumptions.isNotEmpty)
          'layout: ${shape == 'bus' ? 'backbone' : shape}',
      ],
      assumptions: [
        if (defaulted)
          'No devices were named, so a small-office pair was assumed '
              '(1 router + 1 switch) - say the devices you want ("2 routers, '
              '1 switch, 4 pcs") to replace it.',
        ..._structureAssumptions(lower, text),
        ...shapeAssumptions,
        ...designReasons,
        if (lower.contains('scanner'))
          'Packet Tracer has no scanner device, so the scanner(s) asked '
              'for were placed as printer(s) — say so if that substitution '
              'is wrong.',
        ..._genericAssumptions(
          switches: switches,
          perSite: perSite,
          sites: sites,
          wantsSerialWan: wantsSerialWan,
          kindCounts: kindCounts,
        ),
      ],
      questions: [
        if (defaulted)
          'Which devices should this lab have? The plan currently assumes '
              '1 router + 1 switch - naming the counts pins it down.',
        ..._briefQuestions(lower),
      ],
      confidence: localConfidence,
      planningSource: 'local',
      interfaces: typed.interfaces,
      routingInstances: typed.routingInstances,
      wirelessProfiles: typed.wirelessProfiles,
      natRules: typed.natRules,
    );
  }

  /// VLAN N's LAN subnet: 192.168.[N].0/24 in documentation space.
  /// Deterministic and human-explainable - "VLAN 20 lives in 192.168.20.0/24".
  static String _vlanSubnet(int vlan) => vlan <= 255
      ? '192.168.$vlan.0/24'
      : '172.${16 + (vlan >> 8)}.${vlan & 255}.0/24';

  /// The two ends of a site-to-site tunnel, read off the plan itself.
  ///
  /// The routers that share a WAN link are the tunnel's ends, and the network
  /// behind each of them is what the tunnel protects. A brief that asks for a
  /// VPN without naming peers or protected subnets ("2 routers, 2 switches
  /// and 8 pcs each, site-to-site ipsec vpn with pre-shared key LabKey1")
  /// still describes a real tunnel, and the adapters' crypto block is keyed
  /// on exactly these four values - left null, the validator reported missing
  /// peers for a plan that plainly had both routers and both LANs.
  static ({String? peerA, String? peerB, String? local, String? remote})
  _tunnelEnds({
    required List<NetNode> nodes,
    required List<NetLink> links,
    required List<InterfaceAddr> addressing,
  }) {
    String typeOf(String name) {
      for (final n in nodes) {
        if (n.name == name) return n.type;
      }
      return '';
    }

    // A WAN port is an interface on a router-to-router link; anything else a
    // router owns is a LAN.
    bool onWan(String node, String iface) {
      for (final l in links) {
        final mine =
            (l.a == node && l.aIf == iface) || (l.b == node && l.bIf == iface);
        if (!mine) continue;
        if (typeOf(l.a) == 'router' && typeOf(l.b) == 'router') return true;
      }
      return false;
    }

    String? wanIp(String node, String iface) {
      for (final a in addressing) {
        if (a.node == node && a.iface == iface) {
          return a.ipCidr.split('/').first;
        }
      }
      return null;
    }

    String? lan(String node) {
      for (final a in addressing) {
        if (a.node != node) continue;
        if (onWan(node, a.iface)) continue;
        return _networkOf(a.ipCidr);
      }
      return null;
    }

    for (final l in links) {
      if (typeOf(l.a) != 'router' || typeOf(l.b) != 'router') continue;
      final peerA = wanIp(l.a, l.aIf);
      final peerB = wanIp(l.b, l.bIf);
      final local = lan(l.a);
      final remote = lan(l.b);
      if (peerA == null || peerB == null || local == null || remote == null) {
        continue;
      }
      return (peerA: peerA, peerB: peerB, local: local, remote: remote);
    }
    return (peerA: null, peerB: null, local: null, remote: null);
  }

  /// The network an interface address belongs to, in CIDR form:
  /// "192.168.1.1/24" -> "192.168.1.0/24".
  static String _networkOf(String cidr) {
    final parts = cidr.split('/');
    final prefix = int.tryParse(parts.length > 1 ? parts[1] : '') ?? 24;
    final octets = parts.first
        .split('.')
        .map((s) => int.tryParse(s) ?? 0)
        .toList();
    if (octets.length != 4) return cidr;
    var ip =
        (octets[0] << 24) | (octets[1] << 16) | (octets[2] << 8) | octets[3];
    final mask = prefix == 0 ? 0 : (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF;
    ip = ip & mask;
    return '${(ip >> 24) & 255}.${(ip >> 16) & 255}.${(ip >> 8) & 255}.'
        '${ip & 255}/$prefix';
  }

  /// The assumption strings of the generic layout, shared by the plain
  /// return path and the security-aware one so the two never drift.
  static List<String> _genericAssumptions({
    required List<NetNode> switches,
    required dynamic perSite,
    required int? sites,
    required bool wantsSerialWan,
    required Map<String, int> kindCounts,
  }) {
    return [
      'Unspecified links use the deterministic local topology layout.',
      'Unspecified router and switch models use the best-fit Packet Tracer models.',
      if (switches.length > 1)
        'Layout: switches are uplinked to routers by free copper ports (a router never gets more interfaces than its model has), a switch that fits nowhere trunks to a cabled sibling and shares its LAN, and the PCs are split evenly across the switches; servers stay on the first switch LAN.',
      if (perSite != null)
        'The brief describes $sites sites, so the devices named after "each" were multiplied by $sites.',
      if (wantsSerialWan)
        'The router-to-router WAN is Serial0/0/0 with the first router as the clocking (DCE) end; the executor fits the serial module and reports the port it actually receives.',
      if ((kindCounts['wireless'] ?? 0) > 0 ||
          (kindCounts['tablet'] ?? 0) > 0 ||
          (kindCounts['smartphone'] ?? 0) > 0 ||
          (kindCounts['tv'] ?? 0) > 0)
        'Wireless clients are placed and associate with the access point; no cable is created for them (Packet Tracer pairs them over the wireless link).',
      if ((kindCounts['cloud'] ?? 0) > 0 || (kindCounts['modem'] ?? 0) > 0)
        'The internet edge is a Cloud-PT / Modem-PT device cabled to the first router, or to the firewall when one was requested.',
      if ((kindCounts['firewall'] ?? 0) > 0)
        'A Firewall-PT (ASA) device is placed, cabled and given a generated ASA base config (inside/outside interfaces, stateful inspection, and a default route); adjust security levels or ACLs in Packet Tracer for anything beyond that.',
      if ((kindCounts['wlc'] ?? 0) > 0)
        'The wireless LAN controller is placed but not cabled: its PT port name varies between builds, so the link is left to you rather than guessed.',
      if ((kindCounts['iot'] ?? 0) > 0)
        'IoT devices are placed and join through the home gateway / IoT registration server; their wireless association is not scripted.',
    ];
  }

  /// How well the parser understood a brief: the score reflects what the
  /// brief actually stated (device counts, routing, addresses) and drops
  /// when the small-office fallback had to supply the devices, so a vague
  /// request never wears the same confidence as a detailed one.
  static double _localConfidence({
    required bool statedCounts,
    required bool statedRouting,
    required bool statedAddresses,
    required bool defaulted,
  }) {
    var score = 0.55;
    if (statedCounts) score += 0.15;
    if (statedRouting) score += 0.05;
    if (statedAddresses) score += 0.05;
    if (defaulted) score -= 0.2;
    return score.clamp(0.35, 0.85).toDouble();
  }

  /// Assumption strings for structures the parser had to complete on its
  /// own: multi-site completion and "more than N" lower bounds. Shared by
  /// the plain and the security-aware return so the two never drift.
  static List<String> _structureAssumptions(String lower, String text) => [
    if (BriefSlotPipeline.completesMultiSite(lower, text))
      'The brief describes ${siteCount(text)} sites with no per-site '
          'breakdown: each site was given its own router and access '
          'switches, the routers are joined by a WAN link, and the devices '
          'were split across the sites. Say the counts per site to pin the '
          'layout.',
    ..._quantityCaveats(lower),
  ];

  /// The plural each device kind is spoken with in notes and questions.

  /// The singular each device kind is spoken with when the count is one.
  static String _kindSingular(String kind) {
    switch (kind) {
      case 'pc':
        return 'PC';
      case 'ap':
        return 'access point';
      default:
        return kind;
    }
  }

  /// The kind a word names ("switches" -> switch, "aps" -> ap), or null.
  static String? kindForWord(String word) {
    final w = word.trim().toLowerCase().replaceAll(_rx133, '');
    for (final e in kindPlurals.entries) {
      if (w == e.key || w == e.value.toLowerCase()) return e.key;
    }
    return w == 'aps' ? 'ap' : null;
  }

  /// The kind named right after a "how many"/"more than" cue: the word
  /// itself, a second word for compounds ("ip phones"), or "access points".
  static String? _kindAfterCueWord(String lower, int from, String word) {
    final direct = kindForWord(word);
    if (direct != null) return direct;
    final rest = lower.substring(from);
    if (word.toLowerCase() == 'access' && _rx134.hasMatch(rest)) {
      return 'access point';
    }
    final next = _rx135.firstMatch(rest);
    return next == null ? null : kindForWord(next.group(1)!);
  }

  /// Questions for counts the brief says it does not know ("i don't know
  /// how many phones").
  static List<String> _howManyQuestions(String lower) {
    final out = <String>[];
    for (final m in _rx136.allMatches(lower)) {
      final kind = _kindAfterCueWord(lower, m.end, m.group(1)!);
      if (kind == null) continue;
      final label = kindPlurals[kind] ?? kind;
      final question =
          'How many $label do you want? Give a number (or a '
          'count per site) and I will plan them in.';
      if (!out.contains(question)) out.add(question);
    }
    return out;
  }

  /// A vague "it should be secure" is a real requirement without a control:
  /// ask which control is wanted instead of guessing one.
  static final RegExp _vagueSecure = RegExp(
    r'\b(?:should|must|needs?\s+to|need\s+to|has\s+to|have\s+to|will)\s+be\s+'
    r'secure\b|\bmake\s+it\s+secure\b|\bkeep\s+it\s+secure\b',
    caseSensitive: false,
  );
  static final RegExp _concreteSecurityWord = RegExp(
    r'\b(?:port\s+security|sticky\s+mac|dhcp\s+snooping|aaa|tacacs\+?|'
    r'radius|ssh|ipsec|vpn|acl|access-list|telnet|hsrp|spanning[- ]tree|'
    r'etherchannel)\b',
    caseSensitive: false,
  );

  static List<String> _vagueSecurityQuestions(String lower) {
    if (!_vagueSecure.hasMatch(lower)) return const [];
    if (_concreteSecurityWord.hasMatch(lower)) return const [];
    return const [
      'What should "secure" cover - port security on the access ports, '
          'SSH-only management, an ACL between the sites, or a VPN?',
    ];
  }

  /// The plan's own questions about this brief, beyond the defaulted-plan
  /// one: unknown counts and vague security asks.
  static List<String> _briefQuestions(String lower) => [
    ..._howManyQuestions(lower),
    ..._vagueSecurityQuestions(lower),
  ].take(4).toList();

  /// Notes for counts stated as lower bounds ("more than 2 switches").
  static List<String> _quantityCaveats(String lower) {
    final out = <String>[];
    for (final m in _rx137.allMatches(lower)) {
      final n = int.parse(m.group(1)!);
      final kind = _kindAfterCueWord(lower, m.end, m.group(2)!);
      if (kind == null) continue;
      final label = n == 1 ? _kindSingular(kind) : (kindPlurals[kind] ?? kind);
      final note =
          'You said "more than $n $label" - the plan uses '
          '${n + 1} as the minimum that satisfies it. Give the exact count '
          'to pin it.';
      if (!out.contains(note)) out.add(note);
    }
    return out;
  }
}
