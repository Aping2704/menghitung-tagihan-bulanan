import 'package:flutter/material.dart';

class Bill {
  int? id;
  String name;
  String type;
  double monthlyCost;
  DateTime dueDate;
  DateTime? createdAt;

  Bill({
    this.id,
    required this.name,
    required this.type,
    required this.monthlyCost,
    required this.dueDate,
    this.createdAt,
  });

  factory Bill.fromJson(Map<String, dynamic> json) {
    return Bill(
      id: json['id'],
      name: json['name'],
      type: json['type'],
      monthlyCost: double.tryParse(json['monthly_cost'].toString()) ?? 0.0,
      dueDate: DateTime.parse(json['due_date']),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'])
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'type': type,
      'monthly_cost': monthlyCost,
      'due_date': dueDate.toIso8601String().split('T')[0],
    };
  }

  String get formattedDueDate {
    return '${dueDate.day}/${dueDate.month}/${dueDate.year}';
  }

  int get daysUntilDue {
    final now = DateTime.now();
    return DateTime(dueDate.year, dueDate.month, dueDate.day)
        .difference(DateTime(now.year, now.month, now.day))
        .inDays;
  }

  String get dueStatus {
    final days = daysUntilDue;
    if (days < 0) {
      return 'Terlambat ${days.abs()} hari';
    } else if (days == 0) {
      return 'Hari ini';
    } else if (days <= 3) {
      return '$days hari lagi';
    } else if (days <= 5) {
      return '$days hari lagi';
    } else if (days <= 10) {
      return '$days hari lagi';
    } else {
      return '$days hari lagi';
    }
  }

  Color get statusColor {
    final days = daysUntilDue;
    if (days < 0) {
      return Colors.red;
    } else if (days == 0) {
      return Colors.orange;
    } else if (days <= 3) {
      return Colors.orange;
    } else if (days <= 5) {
      return Colors.yellow[700]!;
    } else if (days <= 10) {
      return Colors.blue;
    } else {
      return Colors.green;
    }
  }
}
