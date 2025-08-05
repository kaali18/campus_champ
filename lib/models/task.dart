class Task {
  final String id;
  final String userId;
  final String taskType;
  final String taskData;
  final String status;
  final int points;

  Task({
    required this.id,
    required this.userId,
    required this.taskType,
    required this.taskData,
    required this.status,
    required this.points,
  });

  factory Task.fromJson(Map<String, dynamic> json) {
    return Task(
      id: json['_id'],
      userId: json['userId'],
      taskType: json['taskType'],
      taskData: json['taskData'],
      status: json['status'],
      points: json['points'],
    );
  }
}