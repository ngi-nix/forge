{
  forge-lib,
  lib,
  pkgs,
  ...
}:

{
  apps.sequoia-pgp = {
    displayName = "Sequoia PGP";
    description = "Command-line OpenPGP tool with post-quantum cryptography support.";
    categories = with forge-lib.categories; [
      Security
    ];
    usage = ''
      Sequoia PGP (`sq`) is a command-line OpenPGP tool with post-quantum
      cryptography support, implementing draft-ietf-openpgp-pqc.

      #### Generate a key

      ```bash
      sq key generate --own-key --name 'alice' --email 'alice@example.com'
      ```

      #### Encrypt a file

      ```bash
      sq encrypt --recipient-cert alice.pgp message.txt
      ```

      #### Decrypt a file

      ```bash
      sq decrypt --recipient-key alice.key message.txt.pgp
      ```

      #### Sign a file

      ```bash
      sq sign --signer-key alice.key message.txt
      ```
    '';

    links = {
      website = "https://sequoia-pgp.org";
      docs = "https://book.sequoia-pgp.org/";
      source = "https://gitlab.com/sequoia-pgp/sequoia-sq";
    };

    ngi.grants = {
      Review = [
        "Sequoia-Keystore"
        "Sequoia-TPM"
        "Sequoia-commandline"
        "SequoiaChameleon"
      ];
      Commons = [
        "MachineReadable-sq"
        "Sequoia-PQC"
      ];
    };

    programs = {
      packages = [
        pkgs.sequoia-pgp
      ];

      runtimes.shell.enable = true;
    };

    test.programs.script = ''
      sq version 2>&1 | grep "sequoia-openpgp"
    '';
  };
}
