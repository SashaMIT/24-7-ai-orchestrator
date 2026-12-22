#!/usr/bin/perl
# with-owner.pl SECONDS COMMAND...: run COMMAND and never leave anything of it behind. The whole process group ends when
# the command is over, when the time is up, or when nobody waits any more (the ssh connection that started it is gone).
#
#   ssh HOST "cd WORK && perl ~/bin/with-owner.pl 10800 cargo test"
#
# The exit code is the command's own; 124 = time was up, 125 = nobody waited any more.
# Why: on a big test machine, programs lived on for up to a day after the run that had started them was stopped (docs/07).
use strict; use warnings; use POSIX ":sys_wait_h";
my $limit = shift @ARGV; my $start = time; my $looked = $start;
defined(my $child = fork) or die "fork: $!";
if (!$child) { no warnings 'exec'; setpgrp(0, 0); exec { $ARGV[0] } @ARGV; print STDERR "with-owner: $ARGV[0]: $!\n"; exit 127 }
sub over { my ($code) = @_; kill "TERM", -$child; for (1 .. 20) { last unless kill 0, -$child; waitpid(-1, WNOHANG); select undef, undef, undef, 0.1 } kill "KILL", -$child; exit $code }
$SIG{$_} = sub { over(130) } for qw(INT TERM HUP);
sub alone { my $p = getppid; return 1 if $p == 1; my $up = `ps -o ppid= -p $p`; $up =~ s/\s//g; return $up eq "" || $up eq "1" }
while (1) {
  my $done = waitpid $child, WNOHANG;
  if ($done == $child) { my $s = $?; over($s & 127 ? 128 + ($s & 127) : $s >> 8) }
  if (time - $start > $limit) { print STDERR "with-owner: ended after $limit seconds\n"; over(124) }
  if (time - $looked >= 10) { $looked = time; over(125) if alone() }
  select undef, undef, undef, 0.3;
}
