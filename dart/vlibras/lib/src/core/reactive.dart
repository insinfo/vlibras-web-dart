// Copyright (C) Suíte VLibras / LAViD-UFPB (obra original, LGPL-3.0).
// Port em Dart: obra derivada, distribuída sob os mesmos termos da LGPL-3.0.

/// Função que desfaz uma inscrição ou libera um recurso.
typedef Unsubscribe = void Function();

/// Algo que avisa quando muda.
abstract interface class Listenable {
  Unsubscribe listen(void Function() listener);
}

/// Valor observável mínimo, no lugar das stores do zustand.
class Signal<T> implements Listenable {
  T _value;
  final List<void Function()> _listeners = [];
  bool _disposed = false;

  Signal(this._value);

  T get value => _value;

  set value(T next) {
    if (_disposed || next == _value) return;
    _value = next;
    notify();
  }

  /// Atualiza a partir do valor atual.
  void update(T Function(T current) fn) => value = fn(_value);

  /// Avisa os ouvintes mesmo sem troca de valor (listas mutadas, por exemplo).
  void notify() {
    if (_disposed) return;
    for (final l in List.of(_listeners)) {
      l();
    }
  }

  @override
  Unsubscribe listen(void Function() listener) {
    if (_disposed) return () {};
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }

  int get listenerCount => _listeners.length;

  /// Remove todos os ouvintes; o sinal deixa de notificar.
  void dispose() {
    _disposed = true;
    _listeners.clear();
  }

  @override
  String toString() => 'Signal($_value)';
}

/// Junta várias fontes num único [Listenable].
class MergedListenable implements Listenable {
  final List<Listenable> sources;
  MergedListenable(this.sources);

  @override
  Unsubscribe listen(void Function() listener) {
    final subs = [for (final s in sources) s.listen(listener)];
    return () {
      for (final u in subs) {
        u();
      }
    };
  }
}

/// Coleção de recursos liberados juntos (listeners, timers, nós do DOM).
class Disposables {
  final List<Unsubscribe> _items = [];
  bool _disposed = false;

  bool get isDisposed => _disposed;
  int get length => _items.length;

  /// Registra [fn] para rodar em [dispose]. Se já foi liberado, roda agora.
  void add(Unsubscribe fn) {
    if (_disposed) {
      fn();
      return;
    }
    _items.add(fn);
  }

  /// Observa [sources] e roda [fn] a cada mudança (e já na inscrição, se
  /// [immediate]).
  void watch(List<Listenable> sources, void Function() fn,
      {bool immediate = true}) {
    for (final s in sources) {
      add(s.listen(fn));
    }
    if (immediate) fn();
  }

  /// Libera tudo, na ordem inversa do registro.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final fn in _items.reversed.toList()) {
      try {
        fn();
      } catch (_) {
        // Um recurso que falha ao liberar não pode impedir os demais.
      }
    }
    _items.clear();
  }
}
