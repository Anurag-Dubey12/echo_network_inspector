import Foundation

/// Captures an app-owned URLSession data task without replacing its configuration,
/// delegates, authentication, redirects, or network implementation.
public enum EchoURLSession {
  public static func startDataTask(
    in session: URLSession,
    with request: URLRequest,
    completion: @escaping @Sendable (Data?, URLResponse?, Error?) -> Void
  ) -> URLSessionDataTask {
    guard let listener = EchoInspectorNativePlugin.listener(),
          let url = request.url,
          var parts = URLComponents(url: url, resolvingAgainstBaseURL: true) else {
      let task = session.dataTask(with: request, completionHandler: completion)
      task.resume()
      return task
    }
    parts.user = nil
    parts.password = nil
    parts.percentEncodedQuery = nil
    parts.fragment = nil
    guard let safeURL = parts.url?.absoluteString, safeURL.utf16.count <= 2048 else {
      let task = session.dataTask(with: request, completionHandler: completion)
      task.resume()
      return task
    }
    let id = UUID().uuidString
    let method = request.httpMethod ?? "GET"
    let start = DispatchTime.now().uptimeNanoseconds
    let common: [String: Any] = ["id": id, "method": method, "client": "URLSession"]
    var outgoing = common
    outgoing["phase"] = "request"
    outgoing["url"] = safeURL
    if request.httpBodyStream == nil { outgoing["bodyBytes"] = request.httpBody?.count ?? 0 }
    EchoInspectorNativePlugin.emit(outgoing, listener: listener)
    let task = session.dataTask(with: request) { data, response, error in
      var incoming: [String: Any] = ["id": id, "method": method, "client": "URLSession"]
      incoming["phase"] = (error as? URLError)?.code == .cancelled
        ? "cancelled" : (error == nil ? "response" : "error")
      incoming["status"] = (response as? HTTPURLResponse)?.statusCode
      incoming["bodyBytes"] = data?.count
      incoming["elapsedMs"] = Int((DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
      EchoInspectorNativePlugin.emit(incoming, listener: listener)
      completion(data, response, error)
    }
    task.resume()
    return task
  }
}
