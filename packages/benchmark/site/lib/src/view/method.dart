import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../model.dart';
import 'parts.dart';

/// [items] in a sentence, as in `50, 75 and 100`.
String _listed(List<String> items) => items.length < 2
    ? items.join()
    : '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}';

Component _item(String title, String text) => li([
  b([.text('$title.')]),
  .text(' $text'),
]);

/// What the numbers of [machine] were measured on and how, from the
/// facts its runs recorded.
Component method(Sweep sweep, Machine machine) {
  final setup = machine.setup;
  final veth = setup.veth;
  String counted(int? count, String unit) =>
      count == null ? '' : '$count $unit';
  return panel(
    'Machine and method',
    id: 'method',
    sub: 'What every number on this page was measured on and how.',
    children: [
      ul(classes: 'method', [
        _item(
          'Machine',
          '${[setup.instance, setup.cpu, if (setup.cpus case final cpus?) '$cpus CPUs', if (setup.oneThreadPerCore) 'one thread per core', setup.image, if (setup.kernel case final kernel?) 'Linux $kernel'].nonNulls.join(', ')}.'
              '${veth == null ? '' : ' Servers and load tools run in two '
                        'network namespaces joined by a veth pair with threaded '
                        'NAPI, like two hosts on one link: servers on CPUs '
                        '${veth.servers}, load tools on ${veth.load}, the NAPI '
                        'threads of each end on ${_listed(veth.napi)}.'}',
        ),
        _item(
          'Load tool',
          '${[setup.loadTool ?? 'The load tool', if (setup.connections != null) 'with ${counted(setup.connections, 'connections')} kept open'].join(' ')}, '
              'HTTP/1.1 keep-alive'
              '${setup.loadThreads == null ? '' : ', on ${counted(setup.loadThreads, 'threads')}'}. '
              'Saturation is closed loop (each connection sends the next request '
              'as soon as the response arrives)'
              '${setup.seconds == null ? '' : ' for ${counted(setup.seconds, 'seconds')}'}'
              '${setup.saturationRuns == null ? '' : ', taken as the mean of ${counted(setup.saturationRuns, 'runs')}'}. '
              'Then one open-loop run at each of '
              '${_listed([for (final load in setup.loads) '${(load * 100).round()}'])} '
              'percent of that rate gives the latency figures and the delivered '
              'rates. The bars show the saturation rate. In open loop the load '
              'tool paces each connection to its share of the rate and measures '
              'every latency from when the request was due, so a server that '
              'falls behind shows it in the tail.',
        ),
        _item(
          'Isolation',
          'Every target runs against a server process started for it alone, '
              'stopped before the next target.'
              '${sweep.when == null ? '' : ' The sweep ran on ${sweep.when}.'}',
        ),
        _item(
          'Cores',
          'CPU time of the server process (user plus system, from the '
              "kernel's per-process counters) over the run divided by its wall "
              'time.'
              '${veth == null ? '' : " Over veth, the NAPI threads that carry the server's packets are not in it."}',
        ),
        _item(
          'Routes',
          '/plaintext answers 13 bytes with no request headers read. /headers '
              'reads User-Agent, Accept-Language and a cookie from a '
              'browser-like request and answers their lengths. /browser reads '
              'Host, a cookie and If-None-Match and answers 1 KB of JSON with '
              'ETag and Cache-Control, or 304 when the validator matches. The '
              'load tool sends an If-None-Match that never matches, so every '
              'request builds the full page.',
        ),
        if (setup.software.isNotEmpty)
          _item(
            'Software',
            '${[for (final (name, version) in setup.software) '$name $version'].join(', ')}.',
          ),
        _item(
          'Open loop check',
          'After the closed-loop saturation, the load tool offers that same '
              'rate in open loop. A notch on every bar marks what it delivered, '
              'and the hint of the bar and the tables give the figure. The hint '
              'also gives what the 90 and 95 percent runs delivered. The notch '
              'is never above the mean, since the load tool offers exactly that '
              'rate. A shortfall over 10 percent also prints the figure beside '
              'the bar: offering exactly the capacity leaves no slack for the '
              "load tool's own timing, which costs most where latency is "
              'lowest. The 90 or 95 percent figure is the safer one to quote '
              'there.',
        ),
        if (setup.counters)
          _item(
            'Counters',
            'Every run reads the instructions retired and the CPU cycles of '
                'the CPUs the servers are pinned to through perf_event_open, '
                'user and kernel mode, as a whole and not per thread. Nothing '
                'else runs on those CPUs. Instructions per request is that '
                'count over the responses of the run. The NAPI threads and the '
                'load tool are not counted.',
          ),
        _item(
          'Rounds',
          'With more than one round, the sweep runs every target once per '
              'round, against a server started anew, all targets before the '
              'next round. A bar is then the mean over the rounds, its taper '
              'covers the closed-loop runs of every round, and a label notes '
              'rounds more than 5 percent apart. The hint of a bar and the '
              'tables give the rate of each round.',
        ),
        _item(
          'Spread',
          'Every bar is the mean of the closed-loop runs, and its end tapers '
              'from one standard deviation below the mean to one above, so a '
              'crisp end is a repeatable figure and a soft one is not. The hint '
              'of a bar and the tables give the deviation. Differences between '
              'two bars inside their tapers are noise.',
        ),
      ]),
    ],
  );
}

/// The paragraph at the top of the page: what the bars of [machine] are.
String lede(Machine machine) {
  final setup = machine.setup;
  return 'Closed-loop saturation'
      '${setup.connections == null ? '' : ', ${setup.connections} connections'}'
      ', the mean of ${setup.saturationRuns ?? 'the'} runs with the spread of '
      'those runs as a tapered bar end. Every target ran against a server '
      'process of its own'
      '${setup.instance == null ? '' : ' on ${[setup.instance, setup.cpu].nonNulls.join(', ')}'}. '
      "The number in a target's name is its threads, executors or isolates. "
      'Bars are requests per second. Rest the pointer on a bar for the exact '
      'figures, the deviation and the cores the route kept busy.';
}
