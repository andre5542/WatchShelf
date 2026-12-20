# Privacy

This watch app talks only to the server address you enter on the watch, which
is your own Storyteller server (or the helper next to it). The app's author
runs no server and receives nothing from it.

- **Sign-in**: your username and password are sent once, over https, to your
  server, which answers with a sign-in token. The watch keeps the token and the
  server address, and never stores the password.
- **Stored on the watch**: the server address, the token, the downloaded audio
  and your listening positions. Removing the app removes them.
- **Sent to your server**: requests for your book list and audio, and your
  listening position, so your other devices can continue from it.
- **Nothing else**: no analytics, ads or tracking, and nothing goes to the
  app's author or any third party.

Questions: open an issue at github.com/andre5542/WatchShelf.
