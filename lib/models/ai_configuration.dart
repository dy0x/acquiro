enum AiProvider {
  apple('Apple on-device'),
  openAi('OpenAI'),
  deepSeek('DeepSeek');

  final String label;
  const AiProvider(this.label);
}

class AiConfiguration {
  final AiProvider provider;
  final String apiKey;
  final String model;

  const AiConfiguration({
    required this.provider,
    this.apiKey = '',
    this.model = '',
  });
}
