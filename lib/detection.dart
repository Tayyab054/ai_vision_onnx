class Detection {
  final double x1, y1, x2, y2;
  final int classId;
  final String className;
  final double score;

  const Detection({
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    required this.classId,
    required this.className,
    required this.score,
  });
}
