/// How often the background check runs until someone picks another interval
/// in Settings > Notification settings. Absorb ships it off; Athenaeum turns
/// it on so server alerts (a requested book arrived, a story guide finished)
/// and release days reach the phone while the app is closed.
const defaultBackgroundCheckMinutes = 30;
