defmodule TodoMe.Assets do
  use Scenic.Assets.Static,
    otp_app: :todo_me,
    alias: [
      ibm_plex_mono: "fonts/IBMPlexMono-Regular.ttf",
      roboto: "fonts/IBMPlexMono-Regular.ttf",
      roboto_mono: "fonts/IBMPlexMono-Regular.ttf"
    ]
end
