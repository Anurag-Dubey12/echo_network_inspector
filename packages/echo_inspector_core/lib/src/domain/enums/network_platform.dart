/// Execution platform recorded by the inspector at capture time.
enum NetworkPlatform {
  web('Web');

  const NetworkPlatform(this.displayName);

  final String displayName;
}
