/// The three kinds of Pomodoro phases.
enum Phase {
  focus('Focus'),
  shortBreak('Short break'),
  longBreak('Long break');

  const Phase(this.label);

  final String label;

  bool get isBreak => this != Phase.focus;
}
