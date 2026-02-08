//+------------------------------------------------------------------+
//|                                                   ChartArrow.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#include <Arrays/ArrayString.mqh>

class CChartArrow;

class CChartArrowEachProperties {
public:
    CChartArrow* arrow;

    CChartArrowEachProperties() {}
    void Color(color clr);
    void Width(int width);
    void IsHidden(bool isHidden);
};

class CChartArrow {
public:
    string m_name;
    CChartArrowEachProperties each_properties;
    CArrayString names;

    ~CChartArrow() {
        for (int i = 0; i < names.Total(); i++) {
            if (ObjectFind(0, names.At(i)) >= 0)
                ObjectDelete(0, names.At(i));
        }
    }

    CChartArrow() {
        m_name = "";
        each_properties.arrow = GetPointer(this);
    }

    // 基本的な作成メソッド（shift指定）
    bool Create(string name, int shift, double price, int arrowCode, color clr) {
        datetime time = iTime(_Symbol, _Period, shift);
        return Create(name, time, price, arrowCode, clr);
    }

    // 基本的な作成メソッド（datetime指定）
    bool Create(string name, datetime time, double price, int arrowCode, color clr) {
        int counter = 0;
        string base_name = name;
        m_name = name;

        while (ObjectFind(0, m_name) >= 0) {
            counter++;
            m_name = base_name + string(counter);
        }

        if (ObjectCreate(0, m_name, OBJ_ARROW, 0, time, price)) {
            ObjectSetInteger(0, m_name, OBJPROP_ARROWCODE, arrowCode);
            ObjectSetInteger(0, m_name, OBJPROP_COLOR, clr);
            names.Add(m_name);
            // Print("New arrow created: ", m_name);
            return true;
        }
        return false;
    }

    void SetProperties(color clr, int width, bool isHidden) {
        if (m_name == "") {
            Print("Arrow object has not been created yet");
            return;
        }

        ObjectSetInteger(0, m_name, OBJPROP_COLOR, clr);
        ObjectSetInteger(0, m_name, OBJPROP_WIDTH, width);
        ObjectSetInteger(0, m_name, OBJPROP_HIDDEN, isHidden);
    }

    void MovePosition(int newShift, double newPrice) {
        if (m_name == "") {
            Print("Arrow object has not been created yet");
            return;
        }

        if (!ObjectMove(0, m_name, 0, iTime(_Symbol, _Period, newShift), newPrice)) {
            Print(__FUNCTION__, ": Failed to move the arrow! Error = ", GetLastError());
        }
    }

    void DeleteLast() {
        if (names.Total() > 0)
            ObjectDelete(0, names.At(names.Total() - 1));
    }

    // --- 便利メソッド群 ---
    bool Up(string name, int shift, double price) {
        return Create(name, shift, price, 233, clrRed); // 上向き矢印
    }

    bool Down(string name, int shift, double price) {
        return Create(name, shift, price, 234, clrBlue); // 下向き矢印
    }

    bool Win(string name, int shift, double price) {
        return Create(name, shift, price, 161, clrYellow); // 勝ちマーク
    }

    bool Lose(string name, int shift, double price) {
        return Create(name, shift, price, 251, clrYellow); // 負けマーク
    }
};

// CChartArrowEachProperties の実装
void CChartArrowEachProperties::Color(color clr) {
    if(CheckPointer(arrow) != POINTER_INVALID && arrow.m_name != "")
        ObjectSetInteger(0, arrow.m_name, OBJPROP_COLOR, clr);
}

void CChartArrowEachProperties::Width(int width) {
    if(CheckPointer(arrow) != POINTER_INVALID && arrow.m_name != "")
        ObjectSetInteger(0, arrow.m_name, OBJPROP_WIDTH, width);
}

void CChartArrowEachProperties::IsHidden(bool isHidden) {
    if(CheckPointer(arrow) != POINTER_INVALID && arrow.m_name != "")
        ObjectSetInteger(0, arrow.m_name, OBJPROP_HIDDEN, isHidden);
}
