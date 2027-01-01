/// How a token refresh ended.
enum LoginOutcome {
  recovered('Recovered', 'The token was refreshed and the call then worked.'),
  refreshed(
      'Refreshed',
      'The token was refreshed. No rejected call was sent '
          'again.'),
  running('In progress', 'Waiting for the refresh or the next try.'),
  stillRejected(
      'Still rejected',
      'The server refused the call again after the refresh. Check that the '
          'next try uses the new token.'),
  refreshFailed(
      'Refresh failed',
      'The server did not give a new token. Sign the user out or ask them to '
          'sign in again.'),
  notRefreshed(
      'No refresh',
      'The server refused this call, and no token '
          'refresh followed.');

  const LoginOutcome(this.title, this.explanation);

  final String title;
  final String explanation;

  bool get isProblem =>
      const {stillRejected, refreshFailed, notRefreshed}.contains(this);
}
