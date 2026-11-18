import '../models/models.dart';
import '../theme/app_colors.dart';

/// Sample content for the frontend phase. Everything the screens show comes
/// from here until the backend exists.
abstract final class MockData {
  static final _now = DateTime.now();
  static DateTime _daysAgo(int d, {int hour = 9, int minute = 0}) =>
      DateTime(_now.year, _now.month, _now.day - d, hour, minute);

  static final topics = <Topic>[
    Topic(
      id: 't-os',
      code: 'CSC 414',
      name: 'Operating Systems',
      color: AppColors.topicColors[0],
      starred: true,
    ),
    Topic(
      id: 't-ds',
      code: 'CSC 211',
      name: 'Data Structures',
      color: AppColors.topicColors[1],
    ),
    Topic(
      id: 't-ma',
      code: 'MAT 472',
      name: 'Numerical Analysis',
      color: AppColors.topicColors[2],
    ),
    Topic(
      id: 't-bio',
      code: 'BIO 101',
      name: 'Intro Biology',
      color: AppColors.topicColors[4],
    ),
    Topic(
      id: 't-df',
      code: 'DevFest',
      name: 'DevFest Day 1',
      color: AppColors.topicColors[3],
      kind: TopicKind.talk,
    ),
  ];

  static List<Slide> slides() {
    final out = <Slide>[];
    void add(
      String topic,
      int count,
      DateTime start, {
      String? noteId,
      int from = 1,
      bool gallery = false,
    }) {
      for (var i = 0; i < count; i++) {
        final n = from + i;
        out.add(
          Slide(
            id: '$topic-s$n',
            topicId: topic,
            number: n,
            kind: n % 5 == 2
                ? SlideKind.chart
                : n % 7 == 4
                ? SlideKind.diagram
                : SlideKind.text,
            capturedAt: start.add(Duration(minutes: 4 * i)),
            noteId: noteId,
            fromGallery: gallery,
          ),
        );
      }
    }

    add('t-os', 23, _daysAgo(12), noteId: 'n-cpu');
    add('t-os', 18, _daysAgo(0, hour: 9, minute: 2), from: 24);
    add('t-ds', 14, _daysAgo(13, hour: 11), noteId: 'n-ll');
    add('t-ma', 16, _daysAgo(17, hour: 10), noteId: 'n-newton');
    add('t-ma', 6, _daysAgo(1, hour: 10), from: 17, gallery: true);
    add('t-bio', 12, _daysAgo(3, hour: 13), noteId: 'n-cell');
    add('t-df', 30, _daysAgo(29, hour: 14), noteId: 'n-keynote');
    return out;
  }

  /// What a brand-new account starts with: one sample topic with a finished
  /// note and 18 slides waiting, so Generate can be tried straight away.
  static ({Topic topic, List<Slide> slides, Note note}) sampleForNewAccount() {
    final topic = Topic(
      id: 't-os',
      code: 'Sample',
      name: 'Operating Systems (sample)',
      color: AppColors.topicColors[0],
    );
    final slides = [
      for (final s in MockData.slides())
        if (s.topicId == 't-os') s,
    ];
    return (topic: topic, slides: slides, note: cpuScheduling());
  }

  static List<Note> notes() => [
    cpuScheduling(),
    linkedLists(),
    newton(),
    cellStructure(),
    keynote(),
  ];

  static Note cpuScheduling() => Note(
    id: 'n-cpu',
    topicId: 't-os',
    title: 'CPU scheduling',
    createdAt: _daysAgo(12, hour: 11),
    slideCount: 23,
    tags: ['midterm'],
    status: StudyStatus.learning,
    keyPoints: [
      'The scheduler picks which ready process runs next',
      'Shorter average wait means a more responsive system',
      'Round robin uses a fixed time slice, the quantum',
    ],
    sections: [
      const NoteSection(
        title: 'Comparing algorithms',
        expanded: true,
        blocks: [
          ChartBlock(
            id: 'b-cpu-wait',
            kind: ChartKind.bar,
            title: 'Average wait (ms)',
            labels: ['FCFS', 'SJF', 'Round robin'],
            series: [
              ChartSeries(name: 'Wait', values: [17, 7, 11]),
            ],
            sources: [
              SourceRef(12, region: [0.08, 0.22, 0.92, 0.88]),
            ],
            confidence: 0.91,
          ),
        ],
      ),
      const NoteSection(
        title: 'Process states',
        blocks: [
          DiagramBlock(
            id: 'b-cpu-states',
            preset: DiagramPreset.state,
            title: 'Process states',
            nodes: [
              DiagramNode('ready', 'Ready'),
              DiagramNode('running', 'Running', emphasis: true),
              DiagramNode('waiting', 'Waiting'),
            ],
            edges: [
              DiagramEdge('ready', 'running', label: 'dispatch'),
              DiagramEdge('running', 'ready', label: 'quantum ends'),
              DiagramEdge('running', 'waiting', label: 'I/O'),
              DiagramEdge('waiting', 'ready', label: 'I/O done'),
            ],
            sources: [SourceRef(14)],
          ),
        ],
      ),
    ],
    cards: _cards('cpu', [
      ('Which algorithm had the shortest average wait?', 'SJF, at 7 ms.', 12),
      (
        'What is the quantum in round robin?',
        'The fixed time slice each process gets.',
        16,
      ),
      ('What moves a process from Running to Waiting?', 'It asks for I/O.', 14),
    ]),
  );

  /// The note the app "generates" from today's 18 CSC 414 slides.
  static Note pageReplacement(String id, {int slideCount = 18}) => Note(
    id: id,
    topicId: 't-os',
    title: 'Page replacement',
    createdAt: DateTime.now(),
    slideCount: slideCount,
    tags: ['midterm', 'memory'],
    keyPoints: [
      'Full memory forces the OS to evict a page',
      'LRU has the best hit rate of the three',
      'Clock approximates LRU cheaply',
    ],
    sections: [
      const NoteSection(
        title: 'Why pages get evicted',
        blocks: [
          ParagraphBlock(
            id: 'b-pr-why',
            text:
                'When memory is full, the OS must pick a page to evict before it can load a new one. A better choice means fewer page faults.',
            highlight: 'A better choice means fewer page faults.',
            sources: [SourceRef(3)],
          ),
          CalloutBlock(
            id: 'b-pr-def',
            kind: CalloutKind.definition,
            lines: [
              'Page fault: a program asks for a page that is not in memory.',
            ],
            sources: [SourceRef(4)],
          ),
        ],
      ),
      const NoteSection(
        title: 'Hit rates compared',
        expanded: true,
        blocks: [
          ChartBlock(
            id: 'b-pr-hit',
            kind: ChartKind.bar,
            title: 'Hit rate by algorithm (%)',
            labels: ['FIFO', 'LRU', 'Clock'],
            series: [
              ChartSeries(name: 'Hit rate', values: [52, 88, 71]),
            ],
            sources: [
              SourceRef(7, region: [0.1, 0.2, 0.9, 0.85]),
            ],
            confidence: 0.93,
          ),
          ChartBlock(
            id: 'b-pr-workload',
            kind: ChartKind.groupedBar,
            title: 'Hit rate by workload (%)',
            labels: ['FIFO', 'LRU', 'Clock'],
            series: [
              ChartSeries(name: 'Workload A', values: [52, 88, 71]),
              ChartSeries(name: 'Workload B', values: [61, 92, 80]),
            ],
            sources: [SourceRef(8)],
            confidence: 0.84,
          ),
        ],
      ),
      const NoteSection(
        title: 'Handling a page fault',
        blocks: [
          DiagramBlock(
            id: 'b-pr-fault',
            preset: DiagramPreset.flow,
            title: 'Handling a page fault',
            nodes: [
              DiagramNode('req', 'Page request'),
              DiagramNode('check', 'In memory?'),
              DiagramNode('use', 'Use the page'),
              DiagramNode('fault', 'Page fault', emphasis: true),
              DiagramNode('evict', 'Evict a page'),
              DiagramNode('load', 'Load from disk'),
            ],
            edges: [
              DiagramEdge('req', 'check'),
              DiagramEdge('check', 'use', label: 'yes'),
              DiagramEdge('check', 'fault', label: 'no'),
              DiagramEdge('fault', 'evict', label: 'memory full'),
              DiagramEdge('fault', 'load', label: 'free frame'),
              DiagramEdge('evict', 'load'),
              DiagramEdge('load', 'req', label: 'retry'),
            ],
            sources: [SourceRef(9)],
          ),
        ],
      ),
      const NoteSection(
        title: 'LRU and Clock',
        blocks: [
          ParagraphBlock(
            id: 'b-pr-lru',
            text:
                'LRU evicts the page unused for the longest time, often tracked with a reference bit.',
            sources: [SourceRef(10)],
            confidence: 0.58,
          ),
          CodeBlock(
            id: 'b-pr-code',
            language: 'python',
            code:
                'def clock_evict(frames, hand):\n'
                '    while frames[hand].ref:\n'
                '        frames[hand].ref = 0\n'
                '        hand = (hand + 1) % len(frames)\n'
                '    return hand',
            sources: [SourceRef(12)],
          ),
          CalloutBlock(
            id: 'b-pr-example',
            kind: CalloutKind.example,
            lines: [
              'A workload makes 50 page accesses and 44 are hits.',
              'hit rate = 44 / 50 = 0.88 = 88%',
            ],
            sources: [SourceRef(13)],
          ),
          MathBlock(
            id: 'b-pr-eat',
            latex: r'\text{EAT} = (1-p)\,t_{mem} + p\,t_{fault}',
            sources: [SourceRef(14)],
          ),
          ParagraphBlock(
            id: 'b-pr-added',
            text:
                'In practice, most systems use a Clock variant because true LRU is too costly to track on every access.',
            addedExplanation: true,
            sources: [SourceRef(12)],
            confidence: 0.75,
          ),
        ],
      ),
    ],
    cards: _cards('pr', [
      (
        'Which page replacement algorithm kept the most pages it needed?',
        'LRU, with an 88% hit rate. Clock came second at 71%.',
        7,
      ),
      (
        'What happens on a page fault?',
        'The OS loads the page from disk, then restarts the instruction.',
        9,
      ),
      (
        'Why use Clock instead of true LRU?',
        'It approximates LRU with one reference bit, so it is cheap.',
        12,
      ),
      ('What does FIFO evict?', 'The oldest page in memory.', 5),
    ]),
  );

  static Note linkedLists() => Note(
    id: 'n-ll',
    topicId: 't-ds',
    title: 'Linked lists',
    createdAt: _daysAgo(13, hour: 12),
    slideCount: 14,
    tags: ['final'],
    status: StudyStatus.studied,
    keyPoints: [
      'Each node stores a value and a pointer to the next',
      'Inserting at the head takes constant time',
    ],
    sections: [
      const NoteSection(
        title: 'Structure',
        expanded: true,
        blocks: [
          DiagramBlock(
            id: 'b-ll-chain',
            preset: DiagramPreset.flow,
            title: 'A three-node list',
            nodes: [
              DiagramNode('h', 'head'),
              DiagramNode('a', '7'),
              DiagramNode('b', '3'),
              DiagramNode('c', 'null'),
            ],
            edges: [
              DiagramEdge('h', 'a'),
              DiagramEdge('a', 'b'),
              DiagramEdge('b', 'c'),
            ],
            sources: [SourceRef(3)],
          ),
          TableBlock(
            id: 'b-ll-cost',
            header: ['Operation', 'Array', 'Linked list'],
            rows: [
              ['Access by index', 'O(1)', 'O(n)'],
              ['Insert at head', 'O(n)', 'O(1)'],
              ['Search', 'O(n)', 'O(n)'],
            ],
            sources: [SourceRef(9)],
          ),
        ],
      ),
    ],
    cards: _cards('ll', [
      ('Cost of inserting at the head of a linked list?', 'O(1).', 9),
    ]),
  );

  static Note newton() => Note(
    id: 'n-newton',
    topicId: 't-ma',
    title: 'Newton’s method',
    createdAt: _daysAgo(17, hour: 11),
    slideCount: 16,
    tags: ['formulas', 'midterm'],
    keyPoints: [
      'Uses the tangent line to refine a root estimate',
      'Converges quadratically near a simple root',
    ],
    sections: [
      const NoteSection(
        title: 'The update rule',
        expanded: true,
        blocks: [
          MathBlock(
            id: 'b-nw-rule',
            latex: r"x_{n+1} = x_n - \frac{f(x_n)}{f'(x_n)}",
            sources: [SourceRef(4)],
          ),
          ChartBlock(
            id: 'b-nw-err',
            kind: ChartKind.multiLine,
            title: 'Error by iteration',
            labels: ['1', '2', '3', '4', '5'],
            xLabel: 'Iteration',
            series: [
              ChartSeries(name: 'Newton', values: [0.5, 0.12, 0.01, 0.0001, 0]),
              ChartSeries(
                name: 'Bisection',
                values: [0.5, 0.25, 0.125, 0.0625, 0.031],
              ),
            ],
            sources: [SourceRef(9)],
          ),
        ],
      ),
    ],
    cards: _cards('nw', [
      ('Write Newton’s update rule.', 'x(n+1) = x(n) − f(x(n)) / f′(x(n))', 4),
    ]),
  );

  /// Shows every Tier 1 block type, so each renderer can be checked.
  static Note cellStructure() => Note(
    id: 'n-cell',
    topicId: 't-bio',
    title: 'Cell structure',
    createdAt: _daysAgo(3, hour: 14),
    slideCount: 12,
    tags: ['lab'],
    keyPoints: [
      'Animal cells have a nucleus, mitochondria and a membrane',
      'Cellular respiration releases energy from glucose',
    ],
    sections: [
      const NoteSection(
        title: 'Parts of the cell',
        expanded: true,
        blocks: [
          LabeledImageBlock(
            id: 'b-cell-img',
            title: 'Animal cell',
            pins: [
              ImagePin(0.47, 0.42, 'Nucleus'),
              ImagePin(0.74, 0.62, 'Mitochondrion'),
              ImagePin(0.12, 0.42, 'Cell membrane'),
            ],
            sources: [SourceRef(2)],
          ),
          DiagramBlock(
            id: 'b-cell-hier',
            preset: DiagramPreset.hierarchy,
            title: 'Organization',
            nodes: [
              DiagramNode('cell', 'Cell', emphasis: true),
              DiagramNode('nuc', 'Nucleus'),
              DiagramNode('cyto', 'Cytoplasm'),
              DiagramNode('mem', 'Membrane'),
            ],
            edges: [
              DiagramEdge('cell', 'nuc'),
              DiagramEdge('cell', 'cyto'),
              DiagramEdge('cell', 'mem'),
            ],
            sources: [SourceRef(3)],
          ),
        ],
      ),
      const NoteSection(
        title: 'Energy',
        blocks: [
          MathBlock(
            id: 'b-cell-chem',
            latex: r'\ce{C6H12O6 + 6O2 -> 6CO2 + 6H2O}',
            chemistry: true,
            sources: [SourceRef(6)],
          ),
          DiagramBlock(
            id: 'b-cell-cycle',
            preset: DiagramPreset.cycle,
            title: 'Cell cycle',
            nodes: [
              DiagramNode('g1', 'G1'),
              DiagramNode('s', 'S'),
              DiagramNode('g2', 'G2'),
              DiagramNode('m', 'Mitosis', emphasis: true),
            ],
            edges: [
              DiagramEdge('g1', 's'),
              DiagramEdge('s', 'g2'),
              DiagramEdge('g2', 'm'),
              DiagramEdge('m', 'g1'),
            ],
            sources: [SourceRef(8)],
          ),
        ],
      ),
      const NoteSection(
        title: 'Lab data',
        blocks: [
          ChartBlock(
            id: 'b-cell-scatter',
            kind: ChartKind.scatter,
            title: 'Cell size vs. division time',
            labels: ['10', '12', '14', '16', '18', '20', '22'],
            xLabel: 'Size (µm)',
            yLabel: 'Hours',
            series: [
              ChartSeries(name: 'Cells', values: [14, 15, 17, 18, 21, 22, 24]),
            ],
            sources: [SourceRef(9)],
            confidence: 0.8,
          ),
          ChartBlock(
            id: 'b-cell-hist',
            kind: ChartKind.histogram,
            title: 'Cells by size',
            labels: ['8', '10', '12', '14', '16', '18', '20'],
            series: [
              ChartSeries(name: 'Count', values: [3, 8, 15, 22, 17, 9, 4]),
            ],
            sources: [SourceRef(10)],
          ),
          ChartBlock(
            id: 'b-cell-pie',
            kind: ChartKind.pie,
            title: 'Time in each phase (%)',
            labels: ['G1', 'S', 'G2', 'Mitosis'],
            series: [
              ChartSeries(name: 'Share', values: [40, 30, 20, 10]),
            ],
            sources: [SourceRef(8)],
          ),
        ],
      ),
      const NoteSection(
        title: 'Further reading',
        blocks: [
          CalloutBlock(
            id: 'b-cell-quote',
            kind: CalloutKind.quote,
            lines: [
              'Nothing in biology makes sense except in the light of evolution.',
            ],
            attribution: 'Theodosius Dobzhansky',
            sources: [SourceRef(1)],
          ),
          LinkBlock(
            id: 'b-cell-link',
            title: 'Lab handout, week 3',
            detail: 'Linked from a QR code on slide 12',
            sources: [SourceRef(12)],
          ),
          ImageBlock(
            id: 'b-cell-micro',
            caption: 'Microscope photo, kept as an image',
            sources: [SourceRef(11)],
          ),
        ],
      ),
    ],
    cards: _cards('cell', [
      (
        'Which organelle releases energy from glucose?',
        'The mitochondrion.',
        2,
      ),
      ('Name the four phases of the cell cycle.', 'G1, S, G2 and mitosis.', 8),
    ]),
  );

  static Note keynote() => Note(
    id: 'n-keynote',
    topicId: 't-df',
    title: 'Opening keynote',
    createdAt: _daysAgo(29, hour: 16),
    slideCount: 30,
    tags: ['talks'],
    status: StudyStatus.studied,
    keyPoints: ['On-device models make offline features practical'],
    sections: [
      const NoteSection(
        title: 'Architecture',
        expanded: true,
        blocks: [
          DiagramBlock(
            id: 'b-kn-stack',
            preset: DiagramPreset.stack,
            title: 'App layers',
            nodes: [
              DiagramNode('ui', 'UI', emphasis: true),
              DiagramNode('state', 'State'),
              DiagramNode('data', 'Data'),
              DiagramNode('device', 'On-device model'),
            ],
            sources: [SourceRef(6)],
          ),
        ],
      ),
    ],
  );

  static List<Flashcard> _cards(
    String prefix,
    List<(String, String, int)> raw,
  ) => [
    for (var i = 0; i < raw.length; i++)
      Flashcard(
        id: '$prefix-c$i',
        question: raw[i].$1,
        answer: raw[i].$2,
        slide: raw[i].$3,
      ),
  ];

  /// A plain note for topics without a hand-written sample.
  static Note generic(String id, Topic topic, int slideCount) => Note(
    id: id,
    topicId: topic.id,
    title: '${topic.code} lecture',
    createdAt: DateTime.now(),
    slideCount: slideCount,
    keyPoints: ['Generated from your slides'],
    sections: [
      NoteSection(
        title: 'Overview',
        expanded: true,
        blocks: [
          ParagraphBlock(
            id: '$id-p1',
            text:
                'This is sample text. The real note is written by the AI once the backend is connected.',
            sources: [const SourceRef(1)],
          ),
        ],
      ),
    ],
  );
}
