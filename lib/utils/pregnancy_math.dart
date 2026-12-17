import 'dart:math';
import 'cycle_math.dart';

class PregnancyMath {
  static int getElapsedDays(DateTime lastPeriod, DateTime today) {
    return max(0, CycleMath.daysBetween(lastPeriod, today));
  }

  static int getWeeks(int elapsedDays) {
    return elapsedDays ~/ 7;
  }

  static int getDays(int elapsedDays) {
    return elapsedDays % 7;
  }

  static String formatGestationalAge(int elapsedDays) {
    return "${getWeeks(elapsedDays)} weeks, ${getDays(elapsedDays)} days";
  }

  static DateTime getDueDate(DateTime lastPeriod) {
    return CycleMath.addDays(lastPeriod, 280);
  }

  static int getDaysToDue(DateTime dueDate, DateTime today) {
    return CycleMath.daysBetween(today, dueDate);
  }

  static int getMonths(int weeks) {
    return max(1, (weeks / 4.345).round());
  }

  static String getTrimester(int weeks) {
    if (weeks >= 27) return "Third";
    if (weeks >= 13) return "Second";
    return "First";
  }

  static double getLogoAngle(int elapsedDays) {
    return min(359.0, (elapsedDays / 280) * 360.0);
  }
}
