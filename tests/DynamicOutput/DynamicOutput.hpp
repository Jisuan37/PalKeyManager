#pragma once
#include <stdexcept>
namespace RC {
enum class LogLevel {Error};
namespace Output {
template<LogLevel> void send(const wchar_t*) {throw std::runtime_error("No lab input source");}
}
}
