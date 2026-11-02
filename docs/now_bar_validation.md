# Android Now Bar

The feature is opt-in under Settings → Now Bar → Now Bar 경기 정보. Native
preferences default to disabled. It currently tracks live races and sprints.
Open the app after the session starts to begin tracking; once started, the
foreground service polls every 20 seconds even when Flutter is backgrounded.
It does not remotely launch an activity while the app is closed.

Content follows the iOS Live Activity: localized GP/session, lap count, and top
three driver names and intervals. The compact chip shows the current lap.
Android's BigTextStyle owns layout, typography, and available space; custom
RemoteViews are not used because they are ineligible for Live Updates.

Samsung Android 16+, notification/channel permission, and promoted notification
permission are required. These checks do not prove Now Bar rendering. The
service checks FLAG_PROMOTED_ONGOING after posting and removes the notification
if it was not promoted. There may be a brief OS-managed initial notification;
there is no persistent ordinary-notification fallback. The flag itself also
does not certify that a particular lock-screen surface is visible.

## Device verification (still required)

- Use a Samsung device with developer overrides disabled.
- Enable the app setting and allow notifications/live notifications in system settings.
- In a debug build, tap Now Bar 데모 시작. The demo lasts two minutes and requires
  the same opt-in and permissions as real tracking. Verify collapsed/expanded
  Now Bar, Korean names, lap count, light/dark themes, and tap-to-live navigation.
- If promotion fails, check 상태 다시 확인. Toggle off/on to retry after changing
  system settings. Do not report support based on canPostPromotedNotifications alone.
- Check switch-off, 표시 중지, notification dismissal, session end, permission
  revocation, and loss of network. Dismissal disables the saved preference;
  network failure stops the service after roughly three minutes.
- Check an older/non-Samsung device: no service or ordinary fallback should start.
- Check real race updates while the app is backgrounded. Debug defaults to a
  local live endpoint; use LIVE_JSON_URL pointing at a reachable collector for
  real-data testing. The static demo needs no collector.

Restoring the dataSync foreground service also restores the corresponding Play
Console foreground-service declaration requirement for the next store release.
Android's dataSync timeout is handled by stopping the service.

References: https://developer.android.com/develop/ui/views/notifications/live-update
and https://developer.android.com/develop/background-work/services/fgs/timeout
