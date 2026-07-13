// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appTitle => 'ChatBill';

  @override
  String get navToday => 'Tareas';

  @override
  String get navStats => 'Gastos';

  @override
  String get navGroups => 'Grupos';

  @override
  String get navJournal => 'Notas';

  @override
  String get navActivity => 'Actividad';

  @override
  String get navProfile => 'Perfil';

  @override
  String get today => 'Hoy';

  @override
  String get tomorrow => 'Mañana';

  @override
  String get yesterday => 'Ayer';

  @override
  String get all => 'Todo';

  @override
  String get delete => 'Eliminar';

  @override
  String noTasksFor(Object date) {
    return 'No hay tareas para $date';
  }

  @override
  String doneProgress(Object done, Object total) {
    return '$done/$total completado';
  }

  @override
  String get onlyCreatorCanDelete =>
      'Solo el creador de la tarea puede eliminar tareas grupales.';

  @override
  String get newTask => 'Nueva tarea';

  @override
  String get you => 'Tú';

  @override
  String get goToToday => 'Hoy';

  @override
  String get scheduleCompactMode => 'Compacto';

  @override
  String get scheduleFullDayMode => 'Todo el día';

  @override
  String get activity => 'Actividad';

  @override
  String get markAllRead => 'Marcar todo como leído';

  @override
  String get noActivityYet => 'Sin actividad aún';

  @override
  String get sectionNew => 'NUEVO';

  @override
  String get sectionEarlier => 'MÁS TEMPRANO';

  @override
  String get justNow => 'Ahora mismo';

  @override
  String minAgo(Object count) {
    return 'Hace $count min';
  }

  @override
  String hoursAgo(Object count) {
    return 'Hace ${count}h';
  }

  @override
  String daysAgo(Object count) {
    return 'Hace ${count}d';
  }

  @override
  String get overdue => 'Atrasado';

  @override
  String get taskReminders => 'Recordatorios de Tareas';

  @override
  String get taskRemindersDesc =>
      'Recibe notificaciones antes de que venza una tarea. Solo para tareas con hora programada.';

  @override
  String get exactAlarmPermission =>
      'Se requiere permiso de alarma precisa. Toca para otorgar en Ajustes.';

  @override
  String get remindMe => 'RECORDARME';

  @override
  String minBefore(Object count) {
    return '$count min antes';
  }

  @override
  String hoursBefore(Object count) {
    return '${count}h antes';
  }

  @override
  String get xiaomiExtraTitle => 'Xiaomi / HyperOS · Ajustes Extras';

  @override
  String get xiaomiExtraDesc =>
      'En dispositivos Xiaomi, habilita estos permisos para que las notificaciones no se bloqueen en segundo plano:';

  @override
  String get xiaomiAutostart => '① Habilitar Inicio Automático';

  @override
  String get xiaomiAutostartSub =>
      'Ajustes → Aplicaciones → Administrar aplicaciones → AirMemo → Inicio automático';

  @override
  String get xiaomiBattery => '② Sin restricciones de batería';

  @override
  String get xiaomiBatterySub =>
      'Ajustes → Aplicaciones → Administrar aplicaciones → AirMemo → Batería → Sin restricciones';

  @override
  String get xiaomiNotification => '③ Notificaciones en segundo plano';

  @override
  String get xiaomiNotificationSub =>
      'Ajustes → Notificaciones → AirMemo → Activar todo';

  @override
  String get profile => 'Perfil';

  @override
  String get notSignedIn => 'Sesión no iniciada';

  @override
  String get signInToCustomize => 'Inicia sesión para personalizar tu perfil';

  @override
  String userId(Object id) {
    return 'ID: $id';
  }

  @override
  String get lockScreenWidget => 'Widget de pantalla de bloqueo';

  @override
  String get showOnLockScreen => 'Mostrar en pantalla de bloqueo';

  @override
  String get showOnLockScreenSub =>
      'Mostrar tareas de hoy en la pantalla de bloqueo';

  @override
  String get showGroupTasks => 'Mostrar tareas de grupo';

  @override
  String get showGroupTasksSub => 'Incluir tareas asignadas por otros';

  @override
  String get maxTasksShown => 'Máximo de tareas mostradas';

  @override
  String get lockScreen => 'Pantalla de bloqueo';

  @override
  String get lockScreenNotif => 'Mostrar tareas en pantalla de bloqueo';

  @override
  String get lockScreenNotifSub =>
      'Mostrar tareas de hoy como una notificación persistente';

  @override
  String get notifications => 'Notificaciones';

  @override
  String get pushNotifications => 'Notificaciones Push';

  @override
  String get groupTaskAlerts => 'Alertas de Tareas Grupales';

  @override
  String get doNotDisturb => 'No molestar';

  @override
  String get account => 'Cuenta';

  @override
  String get signInWithEmail => 'Iniciar sesión con correo';

  @override
  String get signInWithGoogle => 'Continuar con Google';

  @override
  String get signUpWithGoogle => 'Registrarse con Google';

  @override
  String get signInWithApple => 'Continuar con Apple';

  @override
  String get signUpWithApple => 'Registrarse con Apple';

  @override
  String get signOut => 'Cerrar sesión';

  @override
  String get appVersion => 'ChatBill v1.0.0';

  @override
  String get editUsername => 'Editar nombre de usuario';

  @override
  String get newUsername => 'Nuevo nombre de usuario';

  @override
  String get cancel => 'Cancelar';

  @override
  String get save => 'Guardar';

  @override
  String get saveChanges => 'Guardar cambios';

  @override
  String get avatarColor => 'Color de avatar';

  @override
  String get createAccount => 'Crear Cuenta';

  @override
  String get signIn => 'Iniciar Sesión';

  @override
  String get username => 'Nombre de usuario';

  @override
  String get email => 'Correo electrónico';

  @override
  String get password => 'Contraseña';

  @override
  String get register => 'Registrarse';

  @override
  String get alreadyHaveAccount => '¿Ya tienes una cuenta?';

  @override
  String get createNewAccount => 'Crear cuenta nueva';

  @override
  String taskCount(Object count) {
    return '$count tarea';
  }

  @override
  String tasksCount(Object count) {
    return '$count tareas';
  }

  @override
  String get language => 'Idioma';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageChinese => '中文';

  @override
  String get languageSpanish => 'Español';

  @override
  String get languageJapanese => '日本語';

  @override
  String get welcomeBack => 'Bienvenido de nuevo';

  @override
  String get joinSubtitle => 'Únete a OneSay con tu correo electrónico';

  @override
  String get signInSubtitle => 'Inicia sesión con tu correo electrónico';

  @override
  String get emailCodeLogin => 'Inicio con código por correo';

  @override
  String get emailPasswordLogin => 'Inicio con correo y contraseña';

  @override
  String get loginWithCode => 'Iniciar con código';

  @override
  String get loginWithPassword => 'Iniciar con contraseña';

  @override
  String get verificationCode => 'Código de verificación';

  @override
  String get sendVerificationCode => 'Enviar código';

  @override
  String get resendVerificationCode => 'Reenviar código';

  @override
  String get forgotPassword => '¿Olvidaste tu contraseña?';

  @override
  String get resetPassword => 'Restablecer contraseña';

  @override
  String get resetPasswordSubtitle =>
      'Define una nueva contraseña con un código por correo';

  @override
  String get newPassword => 'Nueva contraseña';

  @override
  String get confirmPassword => 'Confirmar contraseña';

  @override
  String get passwordsDoNotMatch => 'Las dos contraseñas no coinciden';

  @override
  String get enterVerificationCode => 'Introduce el código de verificación';

  @override
  String get verificationCodeSent => 'Código enviado. Revisa tu correo.';

  @override
  String verificationCodeSentDebug(Object code) {
    return 'Código generado: $code';
  }

  @override
  String get emailVerificationUnavailable =>
      'La verificación por correo no está disponible temporalmente. Inténtalo más tarde.';

  @override
  String get backToSignIn => 'Volver al inicio de sesión';

  @override
  String get inviteCode => 'Código de invitación';

  @override
  String get fillAllFields => 'Por favor, completa todos los campos';

  @override
  String get enterUsername => 'Introduce un nombre de usuario';

  @override
  String get invalidInviteCode => 'Código de invitación no válido';

  @override
  String get alreadyHaveAccountSignIn =>
      '¿Ya tienes una cuenta? Iniciar sesión';

  @override
  String get noAccountSignUp => '¿No tienes una cuenta? Regístrate';

  @override
  String get skipForNow => 'Omitir por ahora';

  @override
  String get groups => 'Grupos';

  @override
  String get loginRequired => 'Inicio de Sesión Requerido';

  @override
  String get loginRequiredBody => 'Inicia sesión para crear o unirte a grupos.';

  @override
  String get later => 'Más tarde';

  @override
  String get createNewGroup => 'Crear un Nuevo Grupo';

  @override
  String get inviteFriends =>
      'Invita a amigos o compañeros de equipo a colaborar';

  @override
  String membersTasks(Object members, Object tasks) {
    return '$members miembros · $tasks tareas';
  }

  @override
  String completedCount(Object done, Object total) {
    return '$done / $total completado';
  }

  @override
  String doneCount(Object done, Object total) {
    return '$done / $total completado';
  }

  @override
  String joinCodeCopied(Object code) {
    return 'Código de unión copiado: $code';
  }

  @override
  String codeLabel(Object code) {
    return 'Código: $code';
  }

  @override
  String get share => 'Compartir';

  @override
  String get leave => 'Salir';

  @override
  String get membersCanCreate => 'Los miembros pueden crear tareas';

  @override
  String get tabTasks => 'Tareas';

  @override
  String get tabGroupChat => 'Chat de Grupo';

  @override
  String get noGroupTasks => 'Aún no hay tareas en este grupo.';

  @override
  String get groupTasksFilterAll => 'Todo';

  @override
  String get groupTasksFilterToday => 'Hoy';

  @override
  String get groupTasksFilterPending => 'Pendiente';

  @override
  String get groupTasksFilterDone => 'Completado';

  @override
  String get messageGroupHint => 'Escribir mensaje...';

  @override
  String get leaveGroupTitle => '¿Salir del grupo?';

  @override
  String leaveGroupBody(Object name) {
    return '¿Salir de \"$name\"? Puedes volver a unirte con el código.';
  }

  @override
  String get newGroup => 'Nuevo Grupo';

  @override
  String get groupNameHint => 'Nombre del grupo...';

  @override
  String get passwordOptional => 'Contraseña (opcional)';

  @override
  String get maxMembers => 'Miembros máx: ';

  @override
  String get color => 'COLOR';

  @override
  String get createGroup => 'Crear Grupo';

  @override
  String get joinGroup => 'Unirse al Grupo';

  @override
  String get enterJoinCode => 'Introduce el código...';

  @override
  String get passwordIfRequired => 'Contraseña (si es requerida)';

  @override
  String get me => 'Yo';

  @override
  String get user => 'Usuario';

  @override
  String get unknown => 'Desconocido';

  @override
  String get recognizing => 'Reconociendo...';

  @override
  String get listening => 'Escuchando...';

  @override
  String get whatToDo => '¿Qué necesitas hacer?';

  @override
  String get addDateTime => 'Añadir fecha y hora';

  @override
  String todayAt(Object time) {
    return 'Hoy, $time';
  }

  @override
  String tomorrowAt(Object time) {
    return 'Mañana, $time';
  }

  @override
  String dateAt(Object date, Object time) {
    return '$date, $time';
  }

  @override
  String get groupSection => 'GRUPO';

  @override
  String get prioritySection => 'PRIORIDAD';

  @override
  String get personal => 'Personal';

  @override
  String get priorityHigh => 'Alta';

  @override
  String get priorityMedium => 'Media';

  @override
  String get priorityLow => 'Baja';

  @override
  String get addReminder => 'Añadir Recordatorio';

  @override
  String get am => 'AM';

  @override
  String get pm => 'PM';

  @override
  String get aiDraftedMemo => 'AI ha redactado tu memo';

  @override
  String get title => 'Título';

  @override
  String get noDueTime => 'Sin hora de vencimiento';

  @override
  String priorityLabel(Object name) {
    return 'Prioridad: $name';
  }

  @override
  String get noGroup => 'Sin grupo';

  @override
  String groupLabel(Object name) {
    return 'Grupo: $name';
  }

  @override
  String get discard => 'Descartar';

  @override
  String get saveNow => 'Guardar ahora';

  @override
  String autoSaved(Object title) {
    return 'Guardado automático: $title';
  }

  @override
  String memoSaved(Object title) {
    return 'Memo guardado: $title';
  }

  @override
  String get noComments =>
      'Aún no hay comentarios.\n¡Sé el primero en decir algo!';

  @override
  String get addComment => 'Añadir comentario...';

  @override
  String fromAssignee(Object name) {
    return 'de $name';
  }

  @override
  String get releaseToCancel => 'Suelta para cancelar';

  @override
  String get slideUpToCancel => 'Desliza hacia arriba para cancelar';

  @override
  String recordingEndsIn(Object seconds) {
    return 'La grabación termina en ${seconds}s';
  }

  @override
  String get tapToDismiss => 'Toca para cerrar';

  @override
  String get analyzing => 'Analizando…';

  @override
  String get keepHolding => 'Sigue presionando, habla ahora…';

  @override
  String get noSpeechDetected => 'No se detectó voz.\nToca para cerrar.';

  @override
  String get recognitionFailed => 'Error de reconocimiento.\nToca para cerrar.';

  @override
  String get voiceNoNetwork => 'Sin conexión de red. Conéctate a internet.';

  @override
  String get weekMon => 'Lun';

  @override
  String get weekTue => 'Mar';

  @override
  String get weekWed => 'Mié';

  @override
  String get weekThu => 'Jue';

  @override
  String get weekFri => 'Vie';

  @override
  String get weekSat => 'Sáb';

  @override
  String get weekSun => 'Dom';

  @override
  String get notifVoiceMemo => 'Memo de Voz';

  @override
  String get notifVoiceMemoDesc =>
      'Notificaciones de guardado automático de memo de voz';

  @override
  String get notifActivity => 'Actividad';

  @override
  String get notifActivityDesc => 'Actualizaciones de tareas y recordatorios';

  @override
  String get notifReminders => 'Recordatorios de Tareas';

  @override
  String get notifRemindersDesc => 'Próximos recordatorios de tareas';

  @override
  String get memoAutoSaved => 'Memo guardado automáticamente';

  @override
  String taskDueIn(Object label) {
    return '⏰ Tarea vence en $label';
  }

  @override
  String reminderAheadHours(Object count) {
    return '${count}h';
  }

  @override
  String reminderAheadMinutes(Object count) {
    return '${count}min';
  }

  @override
  String activityCreated(Object actor, Object title) {
    return '$actor creó \"$title\"';
  }

  @override
  String activityCompleted(Object actor, Object title) {
    return '$actor completó \"$title\"';
  }

  @override
  String activityReopened(Object actor, Object title) {
    return '$actor reabrió \"$title\"';
  }

  @override
  String activityJoinedGroup(Object actor, Object name) {
    return '$actor se unió a \"$name\"';
  }

  @override
  String activityLeftGroup(Object actor, Object name) {
    return '$actor salió de \"$name\"';
  }

  @override
  String activityCreatedGroup(Object actor, Object name) {
    return '$actor creó el grupo \"$name\"';
  }

  @override
  String activityVoiceAuto(Object actor, Object title) {
    return '$actor guardó automáticamente el memo de voz: \"$title\"';
  }

  @override
  String activityVoiceSaved(Object actor, Object title) {
    return '$actor guardó el memo de voz: \"$title\"';
  }

  @override
  String get groupNotFound => 'Grupo no encontrado. Comprueba el código.';

  @override
  String get groupRequiresPassword => 'Este grupo requiere contraseña.';

  @override
  String get incorrectPassword => 'Contraseña incorrecta.';

  @override
  String groupFull(Object max) {
    return 'El grupo está lleno ($max miembros máx).';
  }

  @override
  String get emailAlreadyRegistered => 'El correo ya está registrado';

  @override
  String get accountNotFound => 'Cuenta no encontrada';

  @override
  String get incorrectLoginPassword => 'Contraseña incorrecta';

  @override
  String get googleOnlyAccount =>
      'Esta cuenta usa inicio de sesión con Google. Continúa con Google.';

  @override
  String get googleSignInCancelled =>
      'El inicio de sesión con Google se canceló o falló';

  @override
  String get appleOnlyAccount =>
      'Esta cuenta usa inicio de sesión con Apple. Continúa con Apple.';

  @override
  String get appleSignInCancelled =>
      'El inicio de sesión con Apple se canceló o falló';

  @override
  String get guideSkip => 'Omitir';

  @override
  String get guideNext => 'Siguiente';

  @override
  String get guideStart => 'Empezar';

  @override
  String get guideStep0Title => 'Pestaña Tareas';

  @override
  String get guideStep0Desc =>
      'Abre Tareas aquí. Revisa hoy o la fecha elegida, cambia entre lista y agenda, y gestiona recordatorios, prioridad y elementos de todo el día.';

  @override
  String get guideStep1Title => 'Pestaña Hábitos';

  @override
  String get guideStep1Desc =>
      'Abre Hábitos aquí. Alterna entre los segmentos Hábitos y Estadísticas: registra el check-in por franja horaria en Hábitos, y revisa el mapa de calor, las rachas y la tasa de cumplimiento en Estadísticas.';

  @override
  String get guideStep2Title => 'Pestaña Notas';

  @override
  String get guideStep2Desc =>
      'Abre Notas aquí. Guarda texto, fotos, grabaciones y estados de ánimo, y vuelve a ver tus días por fecha.';

  @override
  String get guideStep3Title => 'Pestaña Perfil';

  @override
  String get guideStep3Desc =>
      'Abre Perfil aquí. Gestiona tu perfil, membresía, temas, idioma y la guía para principiantes.';

  @override
  String get guideStep4Title => 'Botón de voz';

  @override
  String get guideStep4Desc =>
      'Mantén pulsado el micrófono para hablar. La IA detecta tu intención, la dirige a tarea o nota cuando sea posible, y organiza el resultado. Suelta para crear o arrastra fuera para cancelar.';

  @override
  String get guideStep5Title => 'Botón + arrastrable';

  @override
  String get guideStep5Desc =>
      'Arrastra este botón + a cualquiera de los bordes de la pantalla. Tócalo para añadir según la página actual: una tarea, un nuevo hábito o una nota manual.';

  @override
  String get speakTooShort => 'Mantén pulsado para dictar';

  @override
  String get networkWeakManual =>
      'Conexión débil. Pasando al modo de entrada manual...';

  @override
  String get tapAnywhereComplete =>
      'Toca en cualquier lugar para completar AirMemo';

  @override
  String get chooseLangAndTheme => 'Seleccionar idioma y tema de color';

  @override
  String get selectLanguage => 'Seleccionar Idioma';

  @override
  String get chooseThemeColor => 'Elegir Color de Tema';

  @override
  String get appearanceTitle => 'Apariencia';

  @override
  String get themeColorLabel => 'Color del tema';

  @override
  String get backgroundStyleLabel => 'Estilo de fondo';

  @override
  String get backgroundDefault => 'Predeterminado';

  @override
  String get backgroundPurple => 'Púrpura';

  @override
  String get backgroundMint => 'Menta';

  @override
  String get backgroundOrange => 'Naranja';

  @override
  String get backgroundGrey => 'Gris';

  @override
  String get themeClassic => 'Clásico';

  @override
  String get themeBlue => 'Azul';

  @override
  String get themeObsidian => 'Obsidiana';

  @override
  String get themeSakura => 'Cerezo';

  @override
  String get lockScreenLiveActivity => 'Actividad en pantalla bloqueada';

  @override
  String get lockScreenDisplay => 'Mostrar en pantalla bloqueada';

  @override
  String get lockPrivacyShowTitles => 'Mostrar títulos';

  @override
  String get lockPrivacyShowTitlesSub => 'Muestra hasta 3 tareas';

  @override
  String get lockPrivacyCountOnly => 'Solo cantidad';

  @override
  String get lockPrivacyCountOnlySub => 'Oculta los títulos de tareas';

  @override
  String get lockPrivacyOff => 'Desactivado';

  @override
  String get lockPrivacyOffSub => 'Oculta la actividad en vivo';

  @override
  String get helpTutorial => 'Ayuda y tutorial';

  @override
  String get showTutorialGuide => 'Mostrar guía de uso';

  @override
  String get welcomeSubtitle =>
      'Sincronización · Programador de voz con IA ultra rápido';

  @override
  String get nextStep => 'Siguiente';

  @override
  String get back => 'Atrás';

  @override
  String get skipAndStart => 'Omitir e Iniciar Gratis';

  @override
  String get signInOrSignUp => 'Registrarse / Iniciar Sesión';

  @override
  String get subscription => 'Suscripción';

  @override
  String get paywallQuotaTitle => 'Cuota mensual gratis alcanzada';

  @override
  String get paywallUpgradeBody =>
      'Mejora para voz y funciones de IA ilimitadas';

  @override
  String paywallQuotaBody(Object limit) {
    return 'Plan gratis: $limit grabaciones de voz al mes\nSuscríbete para acceso ilimitado';
  }

  @override
  String get subscriptionActivated => '¡Suscripción activada!';

  @override
  String get purchaseFailedRetry => 'Error en la compra, inténtalo de nuevo';

  @override
  String get appleSubscriptionBoundToOtherAccount =>
      'Esta suscripción de Apple ID ya está vinculada a otra cuenta de OneSay. Inicia sesión en esa cuenta o usa otro Apple ID.';

  @override
  String get appleSubscriptionExpired =>
      'Esta suscripción de Apple ha caducado. Suscríbete de nuevo.';

  @override
  String get appleSubscriptionCannotVerify =>
      'No se puede verificar esta suscripción de Apple. Inténtalo más tarde.';

  @override
  String get purchaseRestored => 'Suscripción restaurada';

  @override
  String get restoreNotFound => 'No se encontró una suscripción activa';

  @override
  String get purchaseCancelled =>
      'La compra no se completó. Si ya estás suscrito, usa Restaurar compra o revisa Suscripciones en Ajustes.';

  @override
  String get purchaseCancelledAlreadySubscribed =>
      'Este Apple ID ya tiene una suscripción activa. Usa Restaurar compra para sincronizar tu membresía.';

  @override
  String get restorePurchases => 'Restaurar compra';

  @override
  String get rebindDialogTitle => '¿Transferir la membresía a esta cuenta?';

  @override
  String rebindDialogBody(String accountHint) {
    return 'Esta membresía de Apple está vinculada actualmente a la cuenta $accountHint. ¿Transferirla a la cuenta actual? La cuenta original dejará de ser premium.';
  }

  @override
  String get rebindConfirm => 'Transferir y continuar';

  @override
  String get rebindSuccess => 'Membresía transferida a esta cuenta';

  @override
  String get rebindFailed =>
      'Error en la transferencia, vuelve a intentar la compra';

  @override
  String get yearlyPlan => 'Anual';

  @override
  String get monthlyPlan => 'Mensual';

  @override
  String get bestValue => 'Mejor valor';

  @override
  String get yearlyBillingNote => 'Facturación anual';

  @override
  String get billedMonthly => 'Facturado mensualmente';

  @override
  String get memberFree => 'Gratis';

  @override
  String get memberPremium => 'Premium';

  @override
  String get memberPremiumActive => 'Premium Activo';

  @override
  String memberFreeDesc(Object limit) {
    return 'Plan gratis: $limit grabaciones de voz/mes';
  }

  @override
  String get memberPremiumDesc => 'Grabaciones de voz ilimitadas';

  @override
  String remainingQuota(Object total, Object used) {
    return '$used/$total grabaciones usadas este mes';
  }

  @override
  String get voiceLoginRequired => 'Inicia sesión para usar la voz';

  @override
  String memberLoginPrompt(Object limit) {
    return 'Inicia sesión para $limit grabaciones de voz gratis/mes';
  }

  @override
  String get manageSubscription => 'Gestionar suscripción';

  @override
  String get requestRefund => 'Solicitar reembolso';

  @override
  String get upgradeToPremium => 'Mejorar a Premium';

  @override
  String subscriptionExpiry(Object date) {
    return 'Expira $date';
  }

  @override
  String get expenseTitle => 'Gastos';

  @override
  String get expenseMonthExpense => 'Gasto mensual';

  @override
  String get expenseMonthIncome => 'Ingreso mensual';

  @override
  String get expenseDayExpense => 'Gasto del día';

  @override
  String get expenseDayIncome => 'Ingreso del día';

  @override
  String get expenseNoRecordsDay => 'Sin registros este día';

  @override
  String get expenseNoRecordsMonth => 'Sin registros este mes';

  @override
  String get expenseAddRecord => 'Añadir registro';

  @override
  String get expenseEditRecord => 'Editar registro';

  @override
  String get expenseRecordSaved => 'Registro guardado';

  @override
  String get expenseRecordUpdated => 'Registro actualizado';

  @override
  String get expenseTypeExpense => 'Gasto';

  @override
  String get expenseTypeIncome => 'Ingreso';

  @override
  String get expenseAmount => 'Importe';

  @override
  String get expenseDescription => 'Descripción';

  @override
  String get expenseDescriptionHint => 'Comida, taxi, salario...';

  @override
  String get expenseNotes => 'Notas';

  @override
  String get expenseNotesHint => 'Detalles opcionales';

  @override
  String get expenseCategory => 'Categoría';

  @override
  String get expenseDate => 'Fecha';

  @override
  String get expenseSaveRecord => 'Guardar registro';

  @override
  String get expenseSaveChanges => 'Guardar cambios';

  @override
  String get expenseSelectCategory => 'Seleccionar categoría';

  @override
  String expenseRecordsCount(Object count) {
    return '$count registros';
  }

  @override
  String get expenseInvalidAmount => 'Introduce un importe válido';

  @override
  String get expenseConfirmExpenseTitle => 'Gasto registrado';

  @override
  String get expenseConfirmIncomeTitle => 'Ingreso registrado';

  @override
  String get expenseTapEditAmount => 'Toca para editar el importe';

  @override
  String get expenseNoDescription => 'Sin descripción';

  @override
  String get expenseEditAmount => 'Editar importe';

  @override
  String get expenseAutoSaved => 'Guardado automáticamente';

  @override
  String get expenseCategoryFood => 'Comida';

  @override
  String get expenseCategoryTransport => 'Transporte';

  @override
  String get expenseCategoryShopping => 'Compras';

  @override
  String get expenseCategoryHousing => 'Vivienda';

  @override
  String get expenseCategoryEntertainment => 'Entretenimiento';

  @override
  String get expenseCategoryHealth => 'Salud';

  @override
  String get expenseCategoryEducation => 'Educación';

  @override
  String get expenseCategoryTravel => 'Viajes';

  @override
  String get expenseCategoryUtilities => 'Servicios';

  @override
  String get expenseCategorySalary => 'Salario';

  @override
  String get expenseCategoryInvestment => 'Inversión';

  @override
  String get expenseCategoryOther => 'Otros';

  @override
  String get journalTab => 'Todo';

  @override
  String get activityTab => 'Fecha';

  @override
  String get journalEmpty => 'Sin entradas de diario';

  @override
  String get journalHint => 'Mantén pulsado el mic para grabar tu diario';

  @override
  String get journalTitle => 'Diario';

  @override
  String get journalEditTitle => 'Editar diario';

  @override
  String get journalSaveButton => 'Guardar diario';

  @override
  String get moodPickerTitle => '¿Cómo te sientes?';

  @override
  String get moodHappy => 'Feliz';

  @override
  String get moodExcited => 'Emocionado';

  @override
  String get moodGrateful => 'Agradecido';

  @override
  String get moodCalm => 'Tranquilo';

  @override
  String get moodMeh => 'Normal';

  @override
  String get moodTired => 'Cansado';

  @override
  String get moodAnxious => 'Ansioso';

  @override
  String get moodSad => 'Triste';

  @override
  String get addMood => 'Añadir estado';

  @override
  String get journalDetailTitle => 'Detalle de la nota';

  @override
  String get detailTabText => 'Texto y fotos';

  @override
  String get detailTabAudio => 'Audio';

  @override
  String get detailTabMood => 'Estado';

  @override
  String get writeSomething => 'Escribe algo...';

  @override
  String get cameraLabel => 'Cámara';

  @override
  String get selectPhoto => 'Elegir foto';

  @override
  String get stopRecording => 'Detener';

  @override
  String get addRecording => 'Grabar';

  @override
  String get noAudioYet => 'Sin grabaciones todavía';

  @override
  String get noPhotoYet => 'Sin fotos todavía';

  @override
  String get saveContentBtn => 'Guardar texto';

  @override
  String get savingContent => 'Guardando';

  @override
  String get contentNotEmpty => 'El contenido no puede estar vacío';

  @override
  String get contentSaved => 'Texto guardado';

  @override
  String get moodUpdated => 'Estado actualizado';

  @override
  String get saveFailedWith => 'Error al guardar';

  @override
  String get photoLabel => 'Foto';

  @override
  String get recordingLabel => 'Grabación';

  @override
  String get photoAdded => 'Foto añadida';

  @override
  String get photoAddFailed => 'Error al añadir la foto, inténtalo de nuevo';

  @override
  String get photoDeleted => 'Foto eliminada';

  @override
  String get recordingAdded => 'Grabación añadida';

  @override
  String get recordingDeleted => 'Grabación eliminada';

  @override
  String get recordStartFailed =>
      'Error al iniciar la grabación, inténtalo de nuevo';

  @override
  String get recordingSaveFailed =>
      'Error al guardar la grabación, inténtalo de nuevo';

  @override
  String get micPermissionRequired =>
      'Se necesita permiso de micrófono para grabar';

  @override
  String get imageSavedToPhotos => 'Guardada en Fotos';

  @override
  String get savePhotoFailed => 'Error al guardar';

  @override
  String get playFailedWith => 'Error al reproducir';

  @override
  String get imageViewerLabel => 'Ver imagen';

  @override
  String get voiceInputSemantic => 'Entrada de voz';

  @override
  String get searchHint => 'Buscar';

  @override
  String get filterSearch => 'Buscar';

  @override
  String get filterContentTitle => 'Filtrar por contenido';

  @override
  String get filterByMood => 'Por estado';

  @override
  String get filterByImage => 'Con fotos';

  @override
  String get filterByAudio => 'Con audio';

  @override
  String get filterByFavorite => 'Favoritos';

  @override
  String get editAction => 'Editar';

  @override
  String get favoriteAction => 'Guardar favorito';

  @override
  String get unfavoriteAction => 'Quitar favorito';

  @override
  String get favoriteAdded => 'Añadido a favoritos';

  @override
  String get favoriteRemoved => 'Eliminado de favoritos';

  @override
  String get noteRecordSaveFailedRetry =>
      'Error al guardar, inténtalo de nuevo';

  @override
  String get voiceProcessingFinal => 'Procesando resultado final...';

  @override
  String get voiceCancelHint => 'Suelta para cancelar';

  @override
  String get voiceListeningHint => 'Escuchando, suelta para reconocer';

  @override
  String get voiceError => 'Error de reconocimiento';

  @override
  String get voiceCancelled => 'Cancelado';

  @override
  String get voiceHearing => 'Escuchando';

  @override
  String get voiceMoveBack => 'Desliza hacia arriba para continuar';

  @override
  String voiceRemainingSec(Object sec) {
    return 'Quedan $sec s';
  }

  @override
  String get voiceReleaseHint => 'Suelta para crear';

  @override
  String get filterLabel => 'Filtro';

  @override
  String get notesLabel => 'Notas';

  @override
  String get journalLabel => 'Diario';

  @override
  String get activityLabel => 'Actividad';

  @override
  String get todayLabel => 'Hoy';

  @override
  String get yesterdayLabel => 'Ayer';

  @override
  String journalCount(num count) {
    return '$count entradas';
  }

  @override
  String imageCountLabel(Object count) {
    return '$count fotos';
  }

  @override
  String audioCountLabel(Object count) {
    return '$count grabaciones';
  }

  @override
  String get monthJanuary => 'Enero';

  @override
  String get monthFebruary => 'Febrero';

  @override
  String get monthMarch => 'Marzo';

  @override
  String get monthApril => 'Abril';

  @override
  String get monthMay => 'Mayo';

  @override
  String get monthJune => 'Junio';

  @override
  String get monthJuly => 'Julio';

  @override
  String get monthAugust => 'Agosto';

  @override
  String get monthSeptember => 'Septiembre';

  @override
  String get monthOctober => 'Octubre';

  @override
  String get monthNovember => 'Noviembre';

  @override
  String get monthDecember => 'Diciembre';

  @override
  String yearMonthFormat(Object month, Object year) {
    return '$month $year';
  }

  @override
  String get noNotesToday => 'Sin notas hoy';

  @override
  String noNotesForDate(Object date) {
    return 'Sin notas para $date';
  }

  @override
  String get noNotesRecorded => 'No se registraron notas en este día';

  @override
  String monthDayFormat(Object day, Object month) {
    return '$day/$month';
  }

  @override
  String yearMonthDayFormat(Object day, Object month, Object year) {
    return '$day/$month/$year';
  }

  @override
  String get nothingScheduledToday => 'Nada programado hoy';

  @override
  String get nothingScheduledDay => 'Nada programado este día';

  @override
  String get freeTimeHint => 'Disfruta tu tiempo libre ✨';

  @override
  String get dueToday => 'Hoy';

  @override
  String get calendarLabel => 'Calendario';

  @override
  String heatmapExpense(Object month) {
    return 'Gasto Mensual · $month';
  }

  @override
  String get heatmapLow => 'Bajo';

  @override
  String get heatmapHigh => 'Alto';

  @override
  String dayExpenseFormat(Object day) {
    return 'Día $day';
  }

  @override
  String dayExpenseTodayFormat(Object day) {
    return 'Hoy · Día $day';
  }

  @override
  String transactionCount(Object cats, Object count) {
    return '$count mov$cats';
  }

  @override
  String get categoryShareTitle => 'Participación';

  @override
  String get noExpenseThisMonth => 'Sin gastos este mes';

  @override
  String get noIncomeThisMonth => 'Sin ingresos este mes';

  @override
  String totalCategories(Object count) {
    return '$count categorías';
  }

  @override
  String get collapseLabel => 'Contraer';

  @override
  String expandAllCategories(Object count) {
    return 'Ver las $count categorías';
  }

  @override
  String get expenseLabel => 'Gasto';

  @override
  String get incomeLabel => 'Ingreso';

  @override
  String incomeTotalFormat(Object amount) {
    return ' · Ingreso ¥$amount';
  }

  @override
  String expenseTotalFormat(Object amount, Object income) {
    return 'Gasto ¥$amount$income';
  }

  @override
  String get polishChip => 'Pulir con IA';

  @override
  String get polishPolishing => 'Puliendo…';

  @override
  String get polishPickerTitle => 'Elige el nivel de pulido';

  @override
  String get polishLightTitle => 'Limpieza ligera';

  @override
  String get polishLightDesc =>
      'Quita muletillas y errores, corrige faltas, mantiene tus palabras';

  @override
  String get polishDeepTitle => 'Reescritura profunda';

  @override
  String get polishDeepDesc =>
      'Reordena la lógica, une frases, estilo más fluido';

  @override
  String get polishDone => 'Pulido';

  @override
  String get polishFailed => 'No se pudo pulir, inténtalo de nuevo';

  @override
  String get polishEmpty => 'Escribe algo antes de pulir';

  @override
  String get polishUndo => 'Deshacer pulido';
}
