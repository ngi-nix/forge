{
  forge-lib,
  config,
  pkgs,
  lib,
  ...
}:

let
  app = config.apps.open-web-calendar;
  usageSnippets = forge-lib.snippets.usage app;

  pythonEnv = pkgs.open-web-calendar.python.withPackages (ps: [
    (ps.toPythonModule pkgs.open-web-calendar)
    ps.gunicorn
  ]);
in

{
  pkgs.open-web-calendar = {
    build.builders.identity = {
      enable = true;
      derivation = pkgs.pkgsOriginal.open-web-calendar;
    };
  };

  apps.open-web-calendar = {
    displayName = "Open Web Calendar";
    description = "Customizable & embeddable web calendar.";
    longDescription = ''
      The Open Web Calendar stack is an open-source set of Python libraries and programs which read and write calendars based on the iCalendar standard. It also aggregates public and private web calendars into a customizable view that can be embedded in a website.
    '';

    categories = with forge-lib.categories; [
      Calendar
    ];

    data = {
      exampleTemplate = "https://open-web-calendar.quelltext.eu/assets/templates/rooms.json";
      exampleCalendar = "https://open-web-calendar.quelltext.eu/assets/calendars/christmas.ics";
      templatesUrl = "https://open-web-calendar.quelltext.eu/templates";
      calendarsUrl = "https://github.com/niccokunzmann/open-web-calendar/tree/master/docs/assets/calendars";
      webUrl = "http://localhost:${toString app.services.components.web.endpoints.web.forwardedPort}";
    };

    usage = ''
      > [!NOTE]
      > You can try Open Web Calendar from the [official hosted instance](https://open-web-calendar.hosted.quelltext.eu) before running it locally.

      First, ${usageSnippets.run-container} or ${usageSnippets.run-nixos}.

      Then, once the service is ready, open the web interface: [${app.data.webUrl}](${app.data.webUrl})

      ##### Preview an example calendar

      Open the [rooms example](${app.data.webUrl}/calendar.html?specification_url=${app.data.exampleTemplate}) to see a week view with three calendars.

      You can find more examples, with live previews and specifications, in the [examples page](${app.data.templatesUrl}) and ICS files in the [calendar assets directory](${app.data.calendarsUrl}).

      ##### Create your own calendar

      First, open the [editor page](${app.data.webUrl}) and optionally add one or more ICS URLs.
      Next, customize your calendar by using the drop-down menu at the bottom of the page to move between the configuration sections and change the options as you go.

      Once you're done, go to the "Use & Embed" section or click on the button with the same name and the resulting calendar URL and iframe will be printed.
      To see the result, either open the link in a new tab or copy the iframe code and embed it in a web page.

      ##### Advanced customization

      Every calendar option is also a URL query parameter, and every [endpoint](https://open-web-calendar.quelltext.eu/dev/api/#endpoints) accepts the same parameters.
      Any value from the [default specification](https://open-web-calendar.quelltext.eu/assets/default_specification.yml) can be passed this way, and query parameters take precedence over the specification file.
      This means a calendar is fully described by its URL, so you can bookmark it, generate it from a script, or embed it as-is.

      For example, this is a week view of the Christmas calendar, with a fixed start date and timezone:

      [Christmas calendar](${app.data.webUrl}/calendar.html?url=${app.data.exampleCalendar}&title=Christmas&timezone=Europe%2FBerlin&date=2024-12-24&tab=week)

      This is the same kind of URL that the "Use & Embed" section of the editor prints, so you can open it in a new tab or paste it into an iframe.

      ###### Endpoints

      The same parameters apply to every endpoint:

      - `/calendar.html` renders the calendar view itself, ready to embed.
      - `/calendar.ics` returns the bundled calendar file, for subscribing from another calendar app.
      - `/calendar.spec` returns the compiled specification, for reuse as a `specification_url`.
      - `/calendar.json` returns metadata about the source calendars, such as their names and colors, as JSON.
      - `/calendar.events.json` returns just the events as JSON, for feeding your own event list.

      For instance, to get the events of the Christmas calendar as JSON:

      ```bash
      curl --get --silent --show-error \
        --data-urlencode "url=${app.data.exampleCalendar}" \
        --data-urlencode "timezone=Europe/Berlin" \
        --data-urlencode "from=2024-12-24" \
        --data-urlencode "to=2024-12-31" \
        "${app.data.webUrl}/calendar.events.json"
      ```

      Here, `--data-urlencode` [percent-encodes](https://en.wikipedia.org/wiki/Percent-encoding) the parameter values (including the calendar URL) for you, so you don't have to do it yourself.
      Note that `/calendar.events.json` additionally requires `from`, `to` and `timezone`, and that its JSON schema may change between versions.

      ${usageSnippets.see-docs}
    '';

    links = {
      website = "https://open-web-calendar.quelltext.eu";
      source = "https://github.com/niccokunzmann/open-web-calendar";
      docs = "https://open-web-calendar.quelltext.eu";
    };

    ngi.grants = {
      Core = [
        "OpenWebCalendar"
        "OpenWebCalendar-recurring"
      ];
    };

    icon = ./icon.svg;

    parameters = {
      port = {
        value = 5000;
        description = "Port of the Open Web Calendar web interface.";
      };
    };

    services = {
      components.web = {
        process = {
          command = "${pythonEnv}/bin/gunicorn";
          argv = [
            "--bind"
            "0.0.0.0:${toString app.parameters.port}"
            "open_web_calendar.app:app"
          ];
          packages = [ pythonEnv ];
        };

        healthcheck = {
          enable = true;
          test = [
            "curl"
            "-fs"
            "${app.data.webUrl}/index.html"
          ];
          packages = [ pkgs.curl ];
          interval = "3s";
          timeout = "3s";
          startPeriod = "10s";
          retries = 10;
        };

        endpoints = {
          web = {
            port = app.parameters.port;
          };
        };
      };

      runtimes = {
        container = {
          enable = true;
        };
        nixos = {
          enable = true;
        };
      };
    };

    test.services = {
      script = ''
        curl="curl --retry 10 --retry-max-time 120 --retry-all-errors"
        $curl "${app.data.webUrl}/index.html" | grep "Open Web Calendar"
      '';
    };
  };
}
