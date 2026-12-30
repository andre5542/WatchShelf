# Privacy

This watch app talks only to the server address that you enter. That is your own Storyteller server, or the helper next to it. The app's author runs no server and receives nothing from the app.

- Sign-in: if you use a code, you sign in on your phone, and the watch never gets your username or password. If you type them on the watch, it sends them once, over https, to your server. The server answers with a sign-in token. The watch never stores the password.
- Stored on the watch: the server address, the token, the proxy header if you set one, the downloaded audio, and your listening positions. If you remove the app, they are removed too.
- Sent to your server: requests for your book list and audio, the proxy header if you set one, and your listening position, so your other devices can continue from it.
- Nothing else: the app has no analytics, ads, or tracking. Nothing goes to the app's author or to a third party.

If you have a question, open an issue at github.com/andre5542/WatchShelf.
