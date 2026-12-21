# Configuration that the NixOS VM and the disk images share.
{
  app,
  forgeConfig,
  ...
}:
{
  networking.hostName = app.name;

  system.stateVersion = forgeConfig.forge.nixosStateVersion;
}
