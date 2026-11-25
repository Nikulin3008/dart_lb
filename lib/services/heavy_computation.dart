int isolateMarker = 0;

/// CPU-інтенсивний підрахунок простих чисел для демонстрації ізолятів.
int countPrimes(int limit) {
  int count = 0;
  for (int n = 2; n <= limit; n++) {
    bool prime = true;
    for (int divisor = 2; divisor * divisor <= n; divisor++) {
      if (n % divisor == 0) {
        prime = false;
        break;
      }
    }
    if (prime) count++;
  }
  return count;
}

int isolatedPrimeCount(int limit) {
  isolateMarker = 99;
  return countPrimes(limit);
}

/// Повертає результат і час саме CPU-обчислення, без старту ізолята.
(int result, int milliseconds) timedIsolatedPrimeCount(int limit) {
  isolateMarker = 99;
  final Stopwatch stopwatch = Stopwatch()..start();
  final int result = countPrimes(limit);
  stopwatch.stop();
  return (result, stopwatch.elapsedMilliseconds);
}
