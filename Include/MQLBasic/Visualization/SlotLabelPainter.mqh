//+------------------------------------------------------------------+
//|                                           SlotLabelPainter.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#ifndef SLOT_LABEL_PAINTER_MQH
#define SLOT_LABEL_PAINTER_MQH

#include <Arrays\ArrayString.mqh>

/**
 * CSlotLabelPainter
 * サブウィンドウの垂直スロット（ステータスドット）に合わせた
 * 固定テキストラベルを描画・管理するクラス。
 */
class CSlotLabelPainter
{
private:
   string         m_prefix;
   int            m_window;
   int            m_max_slots;
   CArrayString   m_label_names;
   
   string         m_font_name;
   int            m_font_size;
   color          m_color;

public:
   /**
    * コンストラクタ
    * @param prefix    オブジェクト名の接頭辞
    * @param max_slots StatusPainterと同じ最大スロット数
    * @param window_id 描画先サブウィンドウID
    */
   CSlotLabelPainter(string prefix, int max_slots, int window_id)
      : m_prefix(prefix), 
        m_max_slots(max_slots),
        m_window(window_id),
        m_font_name("Arial"),
        m_font_size(8),
        m_color(clrWhite)
   {
   }

   ~CSlotLabelPainter()
   {
      Clear();
   }

   /**
    * スタイルの設定
    */
   void SetStyle(string font_name, int font_size, color col)
   {
      m_font_name = font_name;
      m_font_size = font_size;
      m_color = col;
   }

   /**
    * スロットにラベルを描画
    * @param labels ラベル文字列の配列
    */
   void SetLabels(string &labels[])
   {
      int count = MathMin(m_max_slots, ArraySize(labels));
      for(int i = 0; i < count; i++)
      {
         string name = m_prefix + "-slbl-" + IntegerToString(i);
         if(ObjectFind(0, name) < 0)
         {
            ObjectCreate(0, name, OBJ_LABEL, m_window, 0, 0);
            m_label_names.Add(name);
         }
         
         ObjectSetString(0, name, OBJPROP_TEXT, labels[i]);
         ObjectSetInteger(0, name, OBJPROP_COLOR, m_color);
         ObjectSetString(0, name, OBJPROP_FONT, m_font_name);
         ObjectSetInteger(0, name, OBJPROP_FONTSIZE, m_font_size);
         ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
         ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, name, OBJPROP_ZORDER, 10);
      }
      UpdateLayout();
   }

   /**
    * ウィンドウサイズに合わせてラベル位置を更新
    */
   void UpdateLayout()
   {
      int win_height = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS, m_window);
      if(win_height <= 0) return;
      
      double gap = 1.0 / (m_max_slots + 1);
      int total = m_label_names.Total();
      
      for(int i = 0; i < total; i++)
      {
         string name = m_label_names.At(i);
         double y_rel = (m_max_slots - i) * gap;
         
         // 0.0-1.0 スケールをピクセルに変換
         // StatusPainterのドット中心に合わせるため中心補正式(-6)
         int y_pixel = (int)((1.0 - y_rel) * win_height) - 6;
         
         ObjectSetInteger(0, name, OBJPROP_XDISTANCE, 5);
         ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y_pixel);
      }
   }

   void Clear()
   {
      for(int i = m_label_names.Total() - 1; i >= 0; i--)
         ObjectDelete(0, m_label_names.At(i));
      m_label_names.Clear();
   }
};

#endif
