#include "NativeBridge.h"
#include "pch.h"
#include <WitcherNativeBridgeApi.h>

#include <windows.h>

#include <algorithm>
#include <array>
#include <atomic>
#include <cstdint>
#include <deque>
#include <fstream>
#include <list>
#include <mutex>
#include <set>
#include <string>
#include <unordered_map>
#include <cstdio>
#include <cstring>
#include <utility>
#include <vector>

#pragma comment(lib, "version.lib")

namespace wo_native
{
	static std::mutex g_logMutex;
	static std::ofstream g_logFile;
	static std::atomic<bool> g_registrationAttempted{false};
	static std::atomic<bool> g_registrationSucceeded{false};

	void InitLog(const std::string &path)
	{
		std::lock_guard<std::mutex> lock(g_logMutex);
		g_logFile.open(path, std::ios::out | std::ios::trunc);
	}

	void ShutdownLog()
	{
		std::lock_guard<std::mutex> lock(g_logMutex);
		if (g_logFile.is_open())
		{
			g_logFile.flush();
			g_logFile.close();
		}
	}

	void DebugLog(const std::string &text)
	{
		SYSTEMTIME now{};
		GetLocalTime(&now);

		char time[32]{};
		sprintf_s(time, sizeof(time), "%02u:%02u:%02u.%03u", now.wHour, now.wMinute, now.wSecond, now.wMilliseconds);
		const std::string message = std::string(time) + " WitcherOnline debug: " + text;

		OutputDebugStringA((message + "\n").c_str());

		std::lock_guard<std::mutex> lock(g_logMutex);
		if (g_logFile.is_open())
		{
			g_logFile << message << "\n";
			g_logFile.flush();
		}
	}

	static constexpr size_t kMaxQueueDepth = 4096;

	static std::mutex g_queueMutex;
	static std::deque<std::string> g_outbound;
	static std::array<std::string, 5> g_outboundRealtime;
	static std::array<bool, 5> g_outboundRealtimePending{};
	static size_t g_outboundRealtimeCursor = 0;
	static std::list<InboundMessage> g_inbound;
	static std::unordered_map<unsigned long long, std::list<InboundMessage>::iterator> g_inboundReplaceable;
	static InboundMessage g_current;

	static std::mutex g_stateMutex;
	static int g_localId = 0;
	static std::string g_username;
	static std::atomic<bool> g_connected{false};

	// Remastered (5.x) script strings are UTF-8 bytes; Next-Gen (4.x) strings are UTF-16.
	static bool g_utf8Strings = false;

	static bool IsRemasteredHost()
	{
		wchar_t path[MAX_PATH]{};
		if (GetModuleFileNameW(nullptr, path, MAX_PATH) == 0)
			return false;

		DWORD ignored = 0;
		const DWORD bytes = GetFileVersionInfoSizeW(path, &ignored);
		if (bytes == 0)
			return false;

		std::vector<uint8_t> data(bytes);
		VS_FIXEDFILEINFO *info = nullptr;
		UINT infoSize = 0;
		if (!GetFileVersionInfoW(path, 0, bytes, data.data()) || !VerQueryValueW(data.data(), L"\\", reinterpret_cast<LPVOID *>(&info), &infoSize) || !info)
			return false;

		return HIWORD(info->dwFileVersionMS) >= 5;
	}

	static bool IsReplaceableInbound(InboundOpcode opcode)
	{
		return opcode == InboundOpcode::Move || opcode == InboundOpcode::Update1 || opcode == InboundOpcode::Update2 || opcode == InboundOpcode::Update3 || opcode == InboundOpcode::Update4;
	}

	static unsigned long long InboundKey(const InboundMessage &message)
	{
		return (static_cast<unsigned long long>(static_cast<unsigned int>(message.playerId)) << 8) | static_cast<unsigned int>(message.opcode);
	}

	static int OutboundRealtimeSlot(const std::string &payload)
	{
		if (payload.rfind("move ", 0) == 0)
			return 0;
		if (payload.rfind("wo ", 0) == 0)
			return 1;
		if (payload.rfind("wo2 ", 0) == 0)
			return 2;
		if (payload.rfind("wo3 ", 0) == 0)
			return 3;
		if (payload.rfind("wo4 ", 0) == 0)
			return 4;
		return -1;
	}

	static uint32_t LogicalLength(const WNB_String &text)
	{
		return (text.data && text.size > 0) ? text.size - 1 : 0;
	}

	static std::string NarrowPayload(const WNB_String &text)
	{
		std::string out;
		if (!text.data)
			return out;

		const uint32_t length = LogicalLength(text);

		if (g_utf8Strings)
		{
			const char *bytes = reinterpret_cast<const char *>(text.data);
			out.assign(bytes, bytes + length);
			return out;
		}

		out.reserve(length);

		for (uint32_t i = 0; i < length; ++i)
		{
			const wchar_t c = text.data[i];
			out += (c < 256) ? static_cast<char>(c) : '?';
		}
		return out;
	}

	static std::wstring WidenPayload(const std::string &text)
	{
		if (!g_utf8Strings || text.empty())
			return std::wstring(text.begin(), text.end());

		const int chars = MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()), nullptr, 0);
		if (chars <= 0)
			return std::wstring(text.begin(), text.end());

		std::wstring wide(static_cast<size_t>(chars), L'\0');
		MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()), wide.data(), chars);
		return wide;
	}

	static bool ReturnString(void *frame, void *result, const std::string &text)
	{
		const std::wstring wide = WidenPayload(text);
		return WNB_ReturnString(frame, result, wide.c_str(), static_cast<uint32_t>(wide.size()));
	}

	static void ReturnName(void *frame, void *result, const std::string &text)
	{
		const std::wstring wide = WidenPayload(text);
		WNB_ReturnNameFromString(frame, result, wide.c_str());
	}

	static const std::string &CurrentField(int index)
	{
		static const std::string empty;
		if (index < 0 || static_cast<size_t>(index) >= g_current.fields.size())
			return empty;
		return g_current.fields[static_cast<size_t>(index)];
	}

	bool PopOutbound(std::string &payload)
	{
		std::lock_guard<std::mutex> lock(g_queueMutex);

		if (g_outboundRealtimePending[0])
		{
			payload = std::move(g_outboundRealtime[0]);
			g_outboundRealtime[0].clear();
			g_outboundRealtimePending[0] = false;
			return true;
		}

		for (size_t checked = 0; checked < 4; ++checked)
		{
			const size_t slot = 1 + ((g_outboundRealtimeCursor + checked) % 4);
			if (!g_outboundRealtimePending[slot])
				continue;

			payload = std::move(g_outboundRealtime[slot]);
			g_outboundRealtime[slot].clear();
			g_outboundRealtimePending[slot] = false;
			g_outboundRealtimeCursor = (slot - 1 + 1) % 4;
			return true;
		}

		if (!g_outbound.empty())
		{
			payload = std::move(g_outbound.front());
			g_outbound.pop_front();
			return true;
		}

		return false;
	}

	void PushInbound(InboundMessage &&message)
	{
		std::lock_guard<std::mutex> lock(g_queueMutex);
		const bool replaceable = IsReplaceableInbound(message.opcode);
		const unsigned long long key = replaceable ? InboundKey(message) : 0;

		if (replaceable)
		{
			auto found = g_inboundReplaceable.find(key);
			if (found != g_inboundReplaceable.end())
			{
				*(found->second) = std::move(message);
				return;
			}
		}

		if (g_inbound.size() >= kMaxQueueDepth)
		{
			if (IsReplaceableInbound(g_inbound.front().opcode))
				g_inboundReplaceable.erase(InboundKey(g_inbound.front()));
			g_inbound.pop_front();
		}

		g_inbound.push_back(std::move(message));
		if (replaceable)
		{
			auto inserted = g_inbound.end();
			--inserted;
			g_inboundReplaceable[key] = inserted;
		}
	}

	void SetLocalId(int id)
	{
		std::lock_guard<std::mutex> lock(g_stateMutex);
		g_localId = id;
	}

	void SetUsername(const std::string &name)
	{
		std::lock_guard<std::mutex> lock(g_stateMutex);
		g_username = name;
	}

	void SetConnected(bool connected)
	{
		g_connected.store(connected);
	}

	void PushControl(InboundOpcode opcode)
	{
		InboundMessage message;
		message.opcode = opcode;
		PushInbound(std::move(message));
	}

	// ---- facts: read the engine's facts database (party leader's quest facts for members) ----

	static bool ReadMemory(const void *address, void *out, size_t size)
	{
		__try
		{
			memcpy(out, address, size);
			return true;
		}
		__except (EXCEPTION_EXECUTE_HANDLER)
		{
			return false;
		}
	}

	struct FactsDbSite
	{
		bool searched = false;
		uint8_t *global = nullptr;
		int32_t countOffset = 0;
		int32_t systemsOffset = 0;
	};
	static FactsDbSite g_factsSite;

	// The facts natives reach the facts DB as game->systems[1] (seen in FactsQuerySum):
	//   mov rax,[rip+game]; ...; cmp dword [rax+count],1; jle; mov rax,[rax+systems]; mov rsi,[rax+8]
	static void FindFactsSite()
	{
		static const int pattern[] = {0x48, 0x8B, 0x05, -1, -1, -1, -1, -1, -1, -1, -1, -1, 0x48, 0x85, 0xC0, 0x0F, 0x84, -1, -1, -1, -1,
		                              0x83, 0xB8, -1, -1, -1, -1, 0x01, 0x0F, 0x8E, -1, -1, -1, -1, 0x48, 0x8B, 0x80, -1, -1, -1, -1, 0x48, 0x8B, 0x70, 0x08};
		const size_t length = sizeof(pattern) / sizeof(pattern[0]);

		g_factsSite.searched = true;
		auto *base = reinterpret_cast<uint8_t *>(GetModuleHandleW(nullptr));
		auto *dos = reinterpret_cast<IMAGE_DOS_HEADER *>(base);
		auto *nt = reinterpret_cast<IMAGE_NT_HEADERS64 *>(base + dos->e_lfanew);
		IMAGE_SECTION_HEADER *section = IMAGE_FIRST_SECTION(nt);
		for (unsigned s = 0; s < nt->FileHeader.NumberOfSections; ++s, ++section)
		{
			if (memcmp(section->Name, ".text", 5) != 0)
				continue;
			uint8_t *text = base + section->VirtualAddress;
			const size_t size = section->Misc.VirtualSize;
			for (size_t i = 0; i + length < size; ++i)
			{
				size_t k = 0;
				while (k < length && (pattern[k] < 0 || text[i + k] == pattern[k]))
					++k;
				if (k != length)
					continue;
				uint8_t *site = text + i;
				g_factsSite.global = site + 7 + *reinterpret_cast<int32_t *>(site + 3);
				g_factsSite.countOffset = *reinterpret_cast<int32_t *>(site + 23);
				g_factsSite.systemsOffset = *reinterpret_cast<int32_t *>(site + 37);
				return;
			}
		}
		DebugLog("facts: code pattern not found; fact sync is off");
	}

	static uint8_t *FindFactsDb()
	{
		if (!g_factsSite.searched)
			FindFactsSite();
		uint8_t *game = nullptr, *systems = nullptr, *facts = nullptr;
		int32_t count = 0;
		if (!g_factsSite.global || !ReadMemory(g_factsSite.global, &game, 8) || !game ||
		    !ReadMemory(game + g_factsSite.countOffset, &count, 4) || count <= 1 ||
		    !ReadMemory(game + g_factsSite.systemsOffset, &systems, 8) || !systems || !ReadMemory(systems + 8, &facts, 8))
			return nullptr;
		return facts;
	}

	static std::string g_factsError;

	// Sums of every fact. 5.01 layout (found by probing): the facts map sits at +0x58 of the facts DB, fact count
	// at +0x64; its nodes come from one pool, [+0x68, +0x80), node size at +0x74 (0x28), free slots linked from
	// +0x78. Node (pack 4): key text +0x00, key size +0x08, entries +0x0C, entry count +0x14, link +0x20; 24-byte
	// entries, the int value first. Anything off (unreadable memory, odd sizes, a used-slot count that doesn't
	// match the fact count) and it reports failure instead of guessing.
	static bool ReadAllFacts(std::unordered_map<std::string, int> &out)
	{
		uint8_t *db = FindFactsDb();
		if (!db)
		{
			g_factsError = "no facts DB";
			return false;
		}
		uint32_t factCount = 0, nodeSize = 0;
		uint8_t *pool = nullptr, *poolEnd = nullptr, *freeHead = nullptr;
		if (!ReadMemory(db + 0x64, &factCount, 4) || !ReadMemory(db + 0x74, &nodeSize, 4) || !ReadMemory(db + 0x68, &pool, 8) ||
		    !ReadMemory(db + 0x80, &poolEnd, 8) || !ReadMemory(db + 0x78, &freeHead, 8) || nodeSize != 0x28 || !pool || poolEnd <= pool ||
		    (poolEnd - pool) % nodeSize != 0 || (poolEnd - pool) / nodeSize > 4000000)
		{
			g_factsError = "map header: facts=" + std::to_string(factCount) + " node size=" + std::to_string(nodeSize);
			return false;
		}

		const size_t capacity = (poolEnd - pool) / nodeSize;
		std::vector<uint8_t> nodes(capacity * nodeSize);
		if (!ReadMemory(pool, nodes.data(), nodes.size()))
		{
			g_factsError = "pool unreadable (" + std::to_string(capacity) + " slots)";
			return false;
		}

		for (const size_t link : {size_t(0x20), size_t(0x00)})
		{
			std::vector<bool> isFree(capacity, false);
			size_t freeSlots = 0;
			for (uint8_t *slot = freeHead; slot >= pool && slot < poolEnd && freeSlots < capacity; ++freeSlots)
			{
				const size_t index = (slot - pool) / nodeSize;
				if ((slot - pool) % nodeSize != 0 || isFree[index])
					break;
				isFree[index] = true;
				slot = *reinterpret_cast<uint8_t **>(nodes.data() + index * nodeSize + link);
			}
			if (capacity - freeSlots != factCount)
				continue;

			out.clear();
			std::vector<uint8_t> entries;
			bool ok = true;
			for (size_t i = 0; i < capacity && ok; ++i)
			{
				if (isFree[i])
					continue;
				const uint8_t *raw = nodes.data() + i * nodeSize;
				const char *key = *reinterpret_cast<const char *const *>(raw);
				const uint32_t keySize = *reinterpret_cast<const uint32_t *>(raw + 0x08);
				uint8_t *values = *reinterpret_cast<uint8_t *const *>(raw + 0x0C);
				const uint32_t valueCount = *reinterpret_cast<const uint32_t *>(raw + 0x14);
				std::string id(keySize > 1 && keySize <= 1024 ? keySize - 1 : 0, '\0');
				if (id.empty() || valueCount > 1000000 || !ReadMemory(key, id.data(), id.size()))
				{
					g_factsError = "odd node " + std::to_string(i) + ": key size " + std::to_string(keySize) + ", entries " + std::to_string(valueCount);
					ok = false;
					break;
				}
				int sum = 0;
				if (valueCount > 0)
				{
					entries.resize(static_cast<size_t>(valueCount) * 24);
					if (!ReadMemory(values, entries.data(), entries.size()))
					{
						g_factsError = "entries unreadable at node " + std::to_string(i);
						ok = false;
						break;
					}
					for (uint32_t v = 0; v < valueCount; ++v)
						sum += *reinterpret_cast<int32_t *>(entries.data() + v * 24);
				}
				out[id] = sum;
			}
			if (ok && out.size() == factCount)
				return true;
			if (ok)
				g_factsError = "read " + std::to_string(out.size()) + " distinct facts, map says " + std::to_string(factCount);
			return false;
		}
		g_factsError = "free list doesn't match the fact count (" + std::to_string(factCount) + " facts, " + std::to_string(capacity) + " slots)";
		return false;
	}

	static std::unordered_map<std::string, int> g_factsBaseline;
	static bool g_factsBaselineValid = false;
	static size_t g_factsPage = 0;
	// facts listed as changed: one that goes back to its old sum is still listed, or a member that took the change
	// would keep it. Kept over a loaded save for the same reason: that is one way a fact goes back.
	static std::set<std::string> g_factsListed;

	// session start (a save loaded): changes are counted from here
	static void WO_FactsBaseline(void *, void *frame, void *result)
	{
		g_factsBaseline.clear();
		g_factsBaselineValid = ReadAllFacts(g_factsBaseline);
		g_factsPage = 0;
		DebugLog("facts: baseline " + std::string(g_factsBaselineValid ? "of " + std::to_string(g_factsBaseline.size()) + " facts" : "failed (" + g_factsError + ")"));
		WNB_ReturnBool(frame, result, g_factsBaselineValid);
	}

	// the mod's own marks in the save (coopEnemies.ws SettleRewards, client.ws resumeTrades) are nobody else's business
	static bool IsOwnMark(const std::string &id)
	{
		return id.rfind("wo_reward_", 0) == 0 || id.rfind("wo_trade_", 0) == 0;
	}

	// "page pages count {id sum}" for facts whose sum changed since the baseline, one page per call in turn
	// (pages keep each message small; a member that joins late gets every page within a few calls)
	static void WO_FactsPage(void *, void *frame, void *result)
	{
		const int pageSize = (std::max)(1, WNB_ReadIntParameter(frame));
		std::unordered_map<std::string, int> current;
		if (!g_factsBaselineValid || !ReadAllFacts(current))
		{
			ReturnString(frame, result, "");
			return;
		}

		for (const auto &fact : current)
		{
			const auto before = g_factsBaseline.find(fact.first);
			if ((before == g_factsBaseline.end() ? fact.second != 0 : before->second != fact.second) && !IsOwnMark(fact.first))
				g_factsListed.insert(fact.first);
		}
		for (const auto &fact : g_factsBaseline)
		{
			if (current.find(fact.first) == current.end() && !IsOwnMark(fact.first))
				g_factsListed.insert(fact.first);
		}
		std::vector<std::pair<std::string, int>> changes;
		for (const std::string &id : g_factsListed)
		{
			const auto now = current.find(id);
			changes.emplace_back(id, now == current.end() ? 0 : now->second);
		}

		const size_t pages = changes.empty() ? 1 : (changes.size() + pageSize - 1) / pageSize;
		const size_t page = g_factsPage++ % pages;
		const size_t first = page * pageSize;
		const size_t last = (std::min)(changes.size(), first + pageSize);
		std::string text = std::to_string(page) + " " + std::to_string(pages) + " " + std::to_string(last - first);
		for (size_t i = first; i < last; ++i)
		{
			std::string id = changes[i].first;
			std::replace(id.begin(), id.end(), ' ', '*');
			text += " " + id + " " + std::to_string(changes[i].second);
		}
		ReturnString(frame, result, text);
	}

	// ---------------------------------------------------------------- scene inputs

	// A game knows the path of the scene it is watching (CStoryScene.GetPath) but not which of the scene's
	// inputs it entered at, and PlayScene needs one by name. Input names are written by hand
	// ("in_first_body", "Input", ...), so a game that wants to play the same scene cannot guess them:
	// scene_inputs.py reads them out of the game's own bundles into scene_inputs.txt, and this hands a
	// scene's inputs to the scripts, cinematic ones marked with a trailing '*'.
	static std::unordered_map<std::string, std::string> g_sceneInputs;
	static bool g_sceneInputsLoaded = false;

	static std::string NormalisePath(std::string path)
	{
		std::replace(path.begin(), path.end(), '/', '\\');
		std::transform(path.begin(), path.end(), path.begin(),
		               [](unsigned char c) { return static_cast<char>(::tolower(c)); });
		return path;
	}

	// <game>\mods\modWitcherOnline\<name>, from the running exe in <game>\bin\x64_dx12
	static std::string ModFile(const char *name)
	{
		char exe[MAX_PATH]{};
		if (GetModuleFileNameA(nullptr, exe, MAX_PATH) == 0)
			return std::string();
		std::string path(exe);
		for (int up = 0; up < 3; ++up)
		{
			const size_t slash = path.find_last_of("\\/");
			if (slash == std::string::npos)
				return std::string();
			path.resize(slash);
		}
		return path + "\\mods\\modWitcherOnline\\" + name;
	}

	static void LoadSceneInputs()
	{
		g_sceneInputsLoaded = true;
		const std::string file = ModFile("scene_inputs.txt");
		std::ifstream in(file);
		if (!in)
		{
			DebugLog("scene inputs: no table at " + file + " (following another player's scene is off)");
			return;
		}
		std::string line;
		while (std::getline(in, line))
		{
			if (!line.empty() && line.back() == '\r')
				line.pop_back();
			const size_t tab = line.find('\t');
			if (line.empty() || line[0] == '#' || tab == std::string::npos)
				continue;
			g_sceneInputs.emplace(NormalisePath(line.substr(0, tab)), line.substr(tab + 1));
		}
		DebugLog("scene inputs: " + std::to_string(g_sceneInputs.size()) + " scenes from " + file);
	}

	static void WO_SceneInputs(void *, void *frame, void *result)
	{
		WNB_String text{};
		const int size = WNB_ReadStringParameter(frame, &text);

		if (!g_sceneInputsLoaded)
			LoadSceneInputs();
		if (size <= 0)
		{
			ReturnString(frame, result, "");
			return;
		}
		const auto found = g_sceneInputs.find(NormalisePath(NarrowPayload(text)));
		ReturnString(frame, result, found == g_sceneInputs.end() ? std::string() : found->second);
	}

	static void WO_Send(void *, void *frame, void *result)
	{
		WNB_String text{};
		const int size = WNB_ReadStringParameter(frame, &text);

		bool queued = false;

		if (!g_connected.load())
		{
			WNB_ReturnBool(frame, result, false);
			return;
		}

		if (size > 0)
		{
			std::string payload = NarrowPayload(text);
			if (!payload.empty())
			{
				std::lock_guard<std::mutex> lock(g_queueMutex);
				const int slot = OutboundRealtimeSlot(payload);

				if (slot >= 0)
				{
					g_outboundRealtime[slot] = std::move(payload);
					g_outboundRealtimePending[slot] = true;
				}
				else
				{
					if (g_outbound.size() >= kMaxQueueDepth)
						g_outbound.pop_front();
					g_outbound.push_back(std::move(payload));
				}

				queued = true;
			}
		}

		WNB_ReturnBool(frame, result, queued);
	}

	static constexpr ULONGLONG kWoTransportIntervalMs = 20;
	static constexpr ULONGLONG kWoGather1IntervalMs = 50;
	static constexpr ULONGLONG kWoGather2IntervalMs = 500;
	static constexpr ULONGLONG kWoGather3IntervalMs = 100;
	static constexpr ULONGLONG kWoGather4IntervalMs = 50;

	static ULONGLONG g_woNextTransportMs = 0;
	static ULONGLONG g_woNextGather1Ms = 0;
	static ULONGLONG g_woNextGather2Ms = 0;
	static ULONGLONG g_woNextGather3Ms = 0;
	static ULONGLONG g_woNextGather4Ms = 0;
	static bool g_woTickWasConnected = false;

	static void ResetWoTickSchedule()
	{
		g_woNextTransportMs = 0;
		g_woNextGather1Ms = 0;
		g_woNextGather2Ms = 0;
		g_woNextGather3Ms = 0;
		g_woNextGather4Ms = 0;
	}

	static bool WoTickDue(ULONGLONG now, ULONGLONG &next, ULONGLONG interval)
	{
		if (next == 0)
		{
			next = now + interval;
			return true;
		}

		if (now < next)
			return false;

		if ((now - next) > interval * 8ULL)
		{
			next = now + interval;
		}
		else
		{
			do
			{
				next += interval;
			} while (next <= now);
		}

		return true;
	}

	static void WO_Tick(void *, void *frame, void *result)
	{
		int mask = 0;
		const bool connected = g_connected.load();

		if (!connected)
		{
			ResetWoTickSchedule();
			g_woTickWasConnected = false;
		}
		else
		{
			if (!g_woTickWasConnected)
			{
				ResetWoTickSchedule();
				g_woTickWasConnected = true;
			}

			const ULONGLONG now = GetTickCount64();

			if (WoTickDue(now, g_woNextTransportMs, kWoTransportIntervalMs))
				mask += 1;
			if (WoTickDue(now, g_woNextGather1Ms, kWoGather1IntervalMs))
				mask += 2;
			if (WoTickDue(now, g_woNextGather2Ms, kWoGather2IntervalMs))
				mask += 4;
			if (WoTickDue(now, g_woNextGather3Ms, kWoGather3IntervalMs))
				mask += 8;
			if (WoTickDue(now, g_woNextGather4Ms, kWoGather4IntervalMs))
				mask += 16;
		}

		WNB_ReturnInt(frame, result, mask);
	}

	static void WO_Poll(void *, void *frame, void *result)
	{
		int opcode = -1;

		{
			std::lock_guard<std::mutex> lock(g_queueMutex);
			if (!g_inbound.empty())
			{
				g_current = std::move(g_inbound.front());
				if (IsReplaceableInbound(g_current.opcode))
					g_inboundReplaceable.erase(InboundKey(g_current));
				g_inbound.pop_front();
				opcode = static_cast<int>(g_current.opcode);
			}
			else
			{
				g_current = InboundMessage();
			}
		}

		WNB_ReturnInt(frame, result, opcode);
	}

	static void WO_Str(void *, void *frame, void *result)
	{
		const int index = WNB_ReadIntParameter(frame);

		if (index == -1)
		{
			ReturnString(frame, result, g_current.sender);
			return;
		}
		if (index == -2)
		{
			ReturnString(frame, result, std::to_string(g_current.playerId));
			return;
		}
		if (index == -3)
		{
			ReturnString(frame, result, std::to_string(g_current.fields.size()));
			return;
		}
		if (index == -4)
		{
			std::string localName;
			{
				std::lock_guard<std::mutex> lock(g_stateMutex);
				localName = g_username;
			}
			ReturnString(frame, result, localName);
			return;
		}
		if (index == -5)
		{
			int localId = 0;
			{
				std::lock_guard<std::mutex> lock(g_stateMutex);
				localId = g_localId;
			}
			ReturnString(frame, result, std::to_string(localId));
			return;
		}

		ReturnString(frame, result, CurrentField(index));
	}

	static void WO_NameAt(void *, void *frame, void *result)
	{
		const int index = WNB_ReadIntParameter(frame);

		if (index == -1)
		{
			ReturnName(frame, result, g_current.sender);
			return;
		}

		ReturnName(frame, result, CurrentField(index));
	}

	// milliseconds on the performance counter, the same clock in every process (tests time events across two games)
	static void WO_ClockMs(void *, void *frame, void *result)
	{
		LARGE_INTEGER count, freq;
		QueryPerformanceCounter(&count);
		QueryPerformanceFrequency(&freq);
		WNB_ReturnInt(frame, result, static_cast<int>((count.QuadPart / (freq.QuadPart / 1000)) & 0x7fffffff));
	}

	// a script string as a name (scripts have no conversion; the co-op layer plays animations it gets by name)
	static void WO_ToName(void *, void *frame, void *result)
	{
		WNB_String text{};
		const int size = WNB_ReadStringParameter(frame, &text);

		ReturnName(frame, result, size > 0 ? NarrowPayload(text) : std::string());
	}

	// a number for a text (FNV-1a over its UTF-8), so that two games can compare a dialogue line without sending it
	static void WO_TextMark(void *, void *frame, void *result)
	{
		WNB_String text{};
		const int size = WNB_ReadStringParameter(frame, &text);
		std::string line;
		if (size > 0 && text.data && !g_utf8Strings)
		{
			// NarrowPayload turns every letter past Latin-1 into the same '?'
			const int wide = static_cast<int>(LogicalLength(text));
			line.resize(static_cast<size_t>(wide) * 3);
			line.resize(WideCharToMultiByte(CP_UTF8, 0, text.data, wide, line.data(), static_cast<int>(line.size()), nullptr, nullptr));
		}
		else if (size > 0)
		{
			line = NarrowPayload(text);
		}
		uint32_t mark = 2166136261u;
		for (const char c : line)
			mark = (mark ^ static_cast<uint8_t>(c)) * 16777619u;
		WNB_ReturnInt(frame, result, static_cast<int>(mark & 0x7fffffff));
	}

	bool RegisterNatives()
	{
		if (g_registrationAttempted.exchange(true))
			return g_registrationSucceeded.load();

		const uint32_t apiVersion = WNB_GetApiVersion();
		if (apiVersion < WNB_API_VERSION)
		{
			DebugLog("WitcherNativeBridge API is too old: found " + std::to_string(apiVersion) + ", need " + std::to_string(WNB_API_VERSION));
			return false;
		}

		g_utf8Strings = IsRemasteredHost();
		DebugLog(std::string("script string encoding: ") + (g_utf8Strings ? "UTF-8 (Remastered)" : "UTF-16 (Next-Gen)"));

		struct NativeRegistration
		{
			const char *name;
			WNB_NativeImplementation implementation;
		};

		const NativeRegistration registrations[] = {
		    {"WO_Send", &WO_Send}, {"WO_Poll", &WO_Poll}, {"WO_Tick", &WO_Tick}, {"WO_Str", &WO_Str}, {"WO_NameAt", &WO_NameAt}, {"WO_ToName", &WO_ToName}, {"WO_ClockMs", &WO_ClockMs},
		    {"WO_FactsBaseline", &WO_FactsBaseline}, {"WO_FactsPage", &WO_FactsPage},
		    {"WO_SceneInputs", &WO_SceneInputs}, {"WO_TextMark", &WO_TextMark},
		};

		int registeredCount = 0;
		bool success = true;

		for (const NativeRegistration &registration : registrations)
		{
			if (WNB_RegisterNative(registration.name, registration.implementation))
			{
				++registeredCount;
				continue;
			}

			DebugLog(std::string("failed to register native through WitcherNativeBridge: ") + registration.name);
			success = false;
		}

		g_registrationSucceeded.store(success);

		DebugLog("WitcherNativeBridge API version=" + std::to_string(apiVersion) + " registered WitcherOnline natives=" + std::to_string(registeredCount) + "/" + std::to_string(sizeof(registrations) / sizeof(registrations[0])));

		return success;
	}

	bool IsConnected()
	{
		return g_connected.load();
	}
} // namespace wo_native
