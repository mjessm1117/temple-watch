// Forward every request from the old Worker URL to the current Godot game.

export default {
  fetch() {
    return Response.redirect('https://mjessm1117.github.io/temple-watch-play/', 302);
  },
};
