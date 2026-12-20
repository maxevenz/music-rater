import 'package:material_ui/material_ui.dart';

import '../database/app_database.dart';
import '../services/auth_service.dart';

class AuthScreen extends StatefulWidget {
  final AuthService authService;
  final ValueChanged<User> onAuthenticated;

  const AuthScreen({
    super.key,
    required this.authService,
    required this.onAuthenticated,
  });

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  // ======================================================
  // СОСТОЯНИЕ ЭКРАНА
  // ======================================================

  bool isRegistration = false;
  bool isLoading = false;

  bool hidePassword = true;
  bool hideConfirmPassword = true;

  bool canClaimCollection = false;
  bool claimExistingCollection = false;
  bool checkingCollection = true;

  String? errorMessage;
  String? collectionError;

  final formKey = GlobalKey<FormState>();

  final usernameController = TextEditingController();

  final displayNameController = TextEditingController();

  final passwordController = TextEditingController();

  final confirmPasswordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    checkExistingCollection();
  }

  @override
  void dispose() {
    usernameController.dispose();
    displayNameController.dispose();
    passwordController.dispose();
    confirmPasswordController.dispose();

    super.dispose();
  }

  // ======================================================
  // ПРОВЕРКА СУЩЕСТВУЮЩЕЙ КОЛЛЕКЦИИ
  // ======================================================

  Future<void> checkExistingCollection() async {
    setState(() {
      checkingCollection = true;
      collectionError = null;
    });

    try {
      final available =
          await widget.authService.canClaimCollection();

      if (!mounted) return;

      setState(() {
        canClaimCollection = available;
        checkingCollection = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        checkingCollection = false;
        collectionError =
            'Не удалось проверить существующую коллекцию.';
      });
    }
  }

  // ======================================================
  // ПЕРЕКЛЮЧЕНИЕ МЕЖДУ ФОРМАМИ
  // ======================================================

  void toggleMode() {
    if (isLoading) return;

    formKey.currentState?.reset();

    setState(() {
      isRegistration = !isRegistration;

      errorMessage = null;

      hidePassword = true;
      hideConfirmPassword = true;

      claimExistingCollection = false;

      passwordController.clear();
      confirmPasswordController.clear();
    });
  }

  // ======================================================
  // ПОДТВЕРЖДЕНИЕ ОТКАЗА ОТ ПЕРЕНОСА
  // ======================================================

  Future<bool> confirmSkipCollection() async {
    final confirmed = await showDialog<bool>(
      context: context,

      builder: (context) => AlertDialog(
        title: const Text('Существующая коллекция'),

        content: const Text(
          'На этом устройстве обнаружена музыкальная '
          'коллекция без владельца.\n\n'
          'Если продолжить без переноса, будет создан '
          'пустой профиль. Автоматический перенос при '
          'последующих регистрациях будет недоступен.',
        ),

        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Вернуться'),
          ),

          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Создать пустой профиль'),
          ),
        ],
      ),
    );

    return confirmed ?? false;
  }

  // ======================================================
  // ОБРАБОТКА АВТОРИЗАЦИИ И РЕГИСТРАЦИИ
  // ======================================================

  Future<void> submit() async {
    if (isLoading) return;

    if (!formKey.currentState!.validate()) return;

    if (isRegistration &&
        (checkingCollection || collectionError != null)) {
      return;
    }

    if (isRegistration &&
        canClaimCollection &&
        !claimExistingCollection) {
      final confirmed = await confirmSkipCollection();

      if (!mounted || !confirmed) return;
    }

    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final User user;

      if (isRegistration) {
        user = await widget.authService.register(
          username: usernameController.text,

          displayName: displayNameController.text,

          password: passwordController.text,

          claimExistingCollection:
              claimExistingCollection,
        );
      } else {
        user = await widget.authService.login(
          username: usernameController.text,

          password: passwordController.text,
        );
      }

      if (!mounted) return;

      widget.onAuthenticated(user);
    } on AuthException catch (error) {
      if (!mounted) return;

      setState(() {
        errorMessage = error.message;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        errorMessage =
            'Произошла ошибка при выполнении операции.';
      });

      debugPrint('Auth error: $error');
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  // ======================================================
  // ЗАГОЛОВОК
  // ======================================================

  Widget buildHeader() {
    return Column(
      children: [
        Container(
          width: 76,
          height: 76,

          decoration: BoxDecoration(
            color: Colors.greenAccent.withValues(alpha: 0.12),

            borderRadius: BorderRadius.circular(22),
          ),

          child: const Icon(
            Icons.graphic_eq_rounded,
            size: 44,
            color: Colors.greenAccent,
          ),
        ),

        const SizedBox(height: 20),

        const Text(
          'Music Rater',

          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.bold,
          ),
        ),

        const SizedBox(height: 8),

        const Text(
          'Ваша персональная музыкальная коллекция',

          textAlign: TextAlign.center,

          style: TextStyle(
            color: Colors.grey,
            fontSize: 15,
          ),
        ),

        const SizedBox(height: 28),

        Text(
          isRegistration
              ? 'Создание аккаунта'
              : 'Вход в аккаунт',

          style: const TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  // ======================================================
  // ОТОБРАЖАЕМОЕ ИМЯ
  // ======================================================

  Widget buildDisplayNameField() {
    return TextFormField(
      controller: displayNameController,

      enabled: !isLoading,

      textInputAction: TextInputAction.next,

      decoration: const InputDecoration(
        labelText: 'Имя',
        hintText: 'Как к вам обращаться?',

        prefixIcon: Icon(Icons.badge_outlined),

        border: OutlineInputBorder(),
      ),

      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Укажите ваше имя';
        }

        if (value.trim().length > 50) {
          return 'Максимум 50 символов';
        }

        return null;
      },
    );
  }

  // ======================================================
  // ЛОГИН
  // ======================================================

  Widget buildUsernameField() {
    return TextFormField(
      controller: usernameController,

      enabled: !isLoading,

      autocorrect: false,
      enableSuggestions: false,

      textInputAction: TextInputAction.next,

      decoration: InputDecoration(
        labelText: 'Логин',

        hintText: isRegistration
            ? 'Придумайте логин'
            : 'Введите логин',

        helperText: isRegistration
            ? 'Латинские буквы, цифры и символ _'
            : null,

        prefixIcon: const Icon(Icons.person_outline),

        border: const OutlineInputBorder(),
      ),

      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Введите логин';
        }

        if (isRegistration && value.trim().length < 3) {
          return 'Минимум 3 символа';
        }

        return null;
      },
    );
  }

  // ======================================================
  // ПАРОЛЬ
  // ======================================================

  Widget buildPasswordField() {
    return TextFormField(
      controller: passwordController,

      enabled: !isLoading,

      obscureText: hidePassword,

      autocorrect: false,
      enableSuggestions: false,

      textInputAction: isRegistration
          ? TextInputAction.next
          : TextInputAction.done,

      onFieldSubmitted: (_) {
        if (!isRegistration) {
          submit();
        }
      },

      decoration: InputDecoration(
        labelText: 'Пароль',

        hintText: isRegistration
            ? 'Минимум 8 символов'
            : 'Введите пароль',

        prefixIcon: const Icon(Icons.lock_outline),

        border: const OutlineInputBorder(),

        suffixIcon: IconButton(
          onPressed: () {
            setState(() {
              hidePassword = !hidePassword;
            });
          },

          icon: Icon(
            hidePassword
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
          ),
        ),
      ),

      validator: (value) {
        if (value == null || value.isEmpty) {
          return 'Введите пароль';
        }

        if (isRegistration && value.length < 8) {
          return 'Минимум 8 символов';
        }

        return null;
      },
    );
  }

  // ======================================================
  // ПОДТВЕРЖДЕНИЕ ПАРОЛЯ
  // ======================================================

  Widget buildConfirmPasswordField() {
    return TextFormField(
      controller: confirmPasswordController,

      enabled: !isLoading,

      obscureText: hideConfirmPassword,

      autocorrect: false,
      enableSuggestions: false,

      textInputAction: TextInputAction.done,

      onFieldSubmitted: (_) => submit(),

      decoration: InputDecoration(
        labelText: 'Подтверждение пароля',

        prefixIcon: const Icon(Icons.lock_outline),

        border: const OutlineInputBorder(),

        suffixIcon: IconButton(
          onPressed: () {
            setState(() {
              hideConfirmPassword =
                  !hideConfirmPassword;
            });
          },

          icon: Icon(
            hideConfirmPassword
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
          ),
        ),
      ),

      validator: (value) {
        if (value == null || value.isEmpty) {
          return 'Повторите пароль';
        }

        if (value != passwordController.text) {
          return 'Пароли не совпадают';
        }

        return null;
      },
    );
  }

  // ======================================================
  // ПЕРЕНОС СУЩЕСТВУЮЩЕЙ КОЛЛЕКЦИИ
  // ======================================================

  Widget buildCollectionOption() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.greenAccent.withValues(alpha: 0.06),

        borderRadius: BorderRadius.circular(12),

        border: Border.all(
          color: Colors.greenAccent.withValues(alpha: 0.25),
        ),
      ),

      child: CheckboxListTile(
        value: claimExistingCollection,

        activeColor: Colors.greenAccent,

        controlAffinity:
            ListTileControlAffinity.leading,

        title: const Text(
          'Перенести существующую коллекцию',

          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),

        subtitle: const Text(
          'Все ранее добавленные треки и оценки '
          'будут привязаны к вашему аккаунту.',
        ),

        onChanged: isLoading
            ? null
            : (value) {
                setState(() {
                  claimExistingCollection =
                      value ?? false;
                });
              },
      ),
    );
  }

  // ======================================================
  // СООБЩЕНИЕ ОБ ОШИБКЕ
  // ======================================================

  Widget buildErrorMessage(String message) {
    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(14),

      decoration: BoxDecoration(
        color: Colors.redAccent.withValues(alpha: 0.10),

        borderRadius: BorderRadius.circular(10),
      ),

      child: Row(
        children: [
          const Icon(
            Icons.error_outline,
            color: Colors.redAccent,
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Text(
              message,

              style: const TextStyle(
                color: Colors.redAccent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ======================================================
  // КНОПКА ВХОДА ИЛИ РЕГИСТРАЦИИ
  // ======================================================

  Widget buildSubmitButton() {
    final disabled = isLoading ||
        (isRegistration &&
            (checkingCollection ||
                collectionError != null));

    return SizedBox(
      width: double.infinity,
      height: 52,

      child: ElevatedButton(
        onPressed: disabled ? null : submit,

        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.greenAccent,
          foregroundColor: Colors.black,

          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),

        child: isLoading
            ? const SizedBox(
                width: 22,
                height: 22,

                child: CircularProgressIndicator(
                  strokeWidth: 2,
                ),
              )
            : Text(
                isRegistration
                    ? 'Зарегистрироваться'
                    : 'Войти',

                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
      ),
    );
  }

  // ======================================================
  // ОСНОВНОЙ ИНТЕРФЕЙС
  // ======================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF101014),

      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),

          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: 470,
            ),

            child: Card(
              color: const Color(0xFF1C1C24),

              elevation: 8,

              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),

              child: Padding(
                padding: const EdgeInsets.all(32),

                child: Form(
                  key: formKey,

                  child: Column(
                    mainAxisSize: MainAxisSize.min,

                    children: [
                      buildHeader(),

                      const SizedBox(height: 24),

                      if (isRegistration) ...[
                        buildDisplayNameField(),

                        const SizedBox(height: 16),
                      ],

                      buildUsernameField(),

                      const SizedBox(height: 16),

                      buildPasswordField(),

                      if (isRegistration) ...[
                        const SizedBox(height: 16),

                        buildConfirmPasswordField(),

                        if (canClaimCollection) ...[
                          const SizedBox(height: 20),

                          buildCollectionOption(),
                        ],

                        if (collectionError != null) ...[
                          const SizedBox(height: 16),

                          buildErrorMessage(
                            collectionError!,
                          ),

                          TextButton(
                            onPressed:
                                checkExistingCollection,

                            child: const Text(
                              'Повторить проверку',
                            ),
                          ),
                        ],
                      ],

                      if (errorMessage != null) ...[
                        const SizedBox(height: 16),

                        buildErrorMessage(errorMessage!),
                      ],

                      const SizedBox(height: 24),

                      buildSubmitButton(),

                      const SizedBox(height: 12),

                      TextButton(
                        onPressed:
                            isLoading ? null : toggleMode,

                        child: Text(
                          isRegistration
                              ? 'Уже есть аккаунт? Войти'
                              : 'Нет аккаунта? Зарегистрироваться',
                        ),
                      ),

                      const SizedBox(height: 12),

                      const Divider(),

                      const SizedBox(height: 12),

                      const Row(
                        mainAxisAlignment:
                            MainAxisAlignment.center,

                        children: [
                          Icon(
                            Icons.storage_outlined,
                            size: 16,
                            color: Colors.grey,
                          ),

                          SizedBox(width: 6),

                          Flexible(
                            child: Text(
                              'Данные хранятся в этом браузере',

                              textAlign: TextAlign.center,

                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}