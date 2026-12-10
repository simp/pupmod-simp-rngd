# This class manages the rngd entropy-gathering daemon from rng-tools.
#
# By default, this class only installs the rng-tools package. The `rngd`
# service is left unmanaged unless `$service_ensure` and/or `$service_enable`
# are set, keeping the blast radius of a bare `include rngd` as small as
# possible.
#
# This module replaces `pupmod-simp-haveged`. On kernels 5.6 and later the
# in-kernel entropy pool no longer blocks, so a userspace entropy daemon is
# rarely required; where one is (e.g. to feed a hardware TRNG to the kernel),
# opt in to service management explicitly.
#
# @param package_name
#   The name of the rng-tools package
#
# @param service_name
#   The name of the rngd service
#
# @param package_ensure
#   Management of the rng-tools package
#
# @param service_ensure
#   The state of the rngd service
#
#   * If this and `$service_enable` are both `undef` (the default), the
#     service is left unmanaged
#   * `running` is not enforced while a condition listed in
#     `$service_start_conditions` holds on the node. `$service_enable` and
#     `stopped` are still applied.
#
# @param service_enable
#   Whether the rngd service should be enabled to start at boot
#
#   * If this and `$service_ensure` are both `undef` (the default), the
#     service is left unmanaged
#
# @param service_start_conditions
#   The conditions under which the OS's systemd unit refuses to start. The
#   default comes from module data and matches the unit each OS family ships
#
#   * `fips`: the unit has `ConditionKernelCommandLine=!fips=1`. It holds when
#     the kernel command line has `fips=1`.
#   * `container`: the unit has `ConditionVirtualization=!container`. It holds
#     when the `virtual` fact names a container runtime.
#   * While a listed condition holds, systemd skips the start and reports
#     success, so `$service_ensure => 'running'` could never converge and is
#     left off the service resource.
#   * Set this to `[]` to always enforce `running`, for example when a
#     drop-in removes the conditions from the unit.
#
# @author https://github.com/simp/pupmod-simp-rngd/graphs/contributors
#
class rngd (
  String[1]                         $package_name,
  String[1]                         $service_name,
  String[1]                         $package_ensure = simplib::lookup('simp_options::package_ensure', { 'default_value' => 'installed' }),
  Optional[Stdlib::Ensure::Service] $service_ensure = undef,
  Optional[Boolean]                 $service_enable = undef,
  Array[Enum['fips', 'container']]  $service_start_conditions,
) {
  package { $package_name: ensure => $package_ensure }

  # systemd skips the start of a unit whose conditions are not met, and the
  # start command still reports success. Enforcing `running` in that state
  # would report a change on every run, so test the same things the unit does.
  $_conditions_held = {
    # The `cmdline` fact holds an Array when a key is repeated
    'fips'      => '1' in [$facts.dig('cmdline', 'fips')].flatten,
    'container' => $facts['virtual'] in [
      'container_other', 'crio', 'docker', 'lxc', 'openvzve', 'podman', 'systemd_nspawn',
    ],
  }

  if ($service_ensure == 'running') and $service_start_conditions.any |$c| { $_conditions_held[$c] } {
    $_service_ensure = undef
  } else {
    $_service_ensure = $service_ensure
  }

  # Keyed on the parameters as given, so that `Service[$service_name]` stays in
  # the catalog for other resources to refer to when `running` is left off.
  if ($service_ensure =~ NotUndef) or ($service_enable =~ NotUndef) {
    service { $service_name:
      ensure     => $_service_ensure,
      enable     => $service_enable,
      hasstatus  => true,
      hasrestart => true,
      require    => Package[$package_name],
    }
  }
}
