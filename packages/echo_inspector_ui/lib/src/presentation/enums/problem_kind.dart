/// A pattern worth fixing, ordered from the most to the least urgent.
enum ProblemKind {
  failing(
    'Keeps failing',
    'Open a call to see the server’s answer. Retry with a growing delay, and show the user what went wrong.',
  ),
  refreshLoop(
    'Login refresh loop',
    'The token is refreshed again and again. Stop after one failed try and ask the user to sign in.',
  ),
  changed(
    'API response changed',
    'The fields differ from earlier responses. Check that the app handles it, and ask the backend team whether it is intended.',
  ),
  slow(
    'Slow',
    'Check the server time first. Cache the result, or show a placeholder while it loads.',
  ),
  large(
    'Large response',
    'Ask the server for fewer fields, smaller pages, or smaller images.',
  ),
  fanOut(
    'Possible N+1',
    'One call per item adds up. Ask for all the items in one request.',
  ),
  duplicate(
    'Repeated request',
    'The same data was requested again within two seconds. Share one result, or check for a rebuild that starts the call.',
  );

  const ProblemKind(this.title, this.suggestion);

  final String title;
  final String suggestion;
}
