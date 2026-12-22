from deepeval.metrics import (
    AnswerRelevancyMetric,
    ContextualRelevancyMetric,
    StepEfficiencyMetric,
    TaskCompletionMetric,
)


# Выберите 3–5 метрик под цели приложения. Не включайте весь список бездумно.
SINGLE_TURN_TRACE_METRICS = [
    TaskCompletionMetric(),
    StepEfficiencyMetric(),
]


SINGLE_TURN_NO_TRACING_METRICS = [
    AnswerRelevancyMetric(),
]


# Для многоходовых evals используйте только разговорные метрики,
# например ConversationCompletenessMetric, RoleAdherenceMetric,
# TurnRelevancyMetric или ConversationalGEval.
MULTI_TURN_METRICS = []


RETRIEVER_SPAN_METRICS = [
    ContextualRelevancyMetric(),
]


GENERATOR_LLM_SPAN_METRICS = [
    AnswerRelevancyMetric(),
]


TOOL_SPAN_METRICS = []


PLANNER_AGENT_SPAN_METRICS = []
