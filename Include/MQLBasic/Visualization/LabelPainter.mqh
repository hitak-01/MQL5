//+------------------------------------------------------------------+
//|                                                 LabelPainter.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#ifndef LABEL_PAINTER_MQH
#define LABEL_PAINTER_MQH

/**
 * CLabelPainter
 * チャート上の指定座標にテキストラベルを描画するクラス。
 */
class CLabelPainter
{
private:
   string         m_prefix;
   string         m_names[];
   
   string         m_font_name;
   int            m_font_size;
   color          m_color;
   ENUM_BASE_CORNER m_corner;

public:
   /**
    * コンストラクタ
    */
   CLabelPainter(string prefix, ENUM_BASE_CORNER corner = CORNER_LEFT_UPPER)
      : m_prefix(prefix),
        m_font_name("Arial Bold"),
        m_font_size(20),
        m_color(clrWhite),
        m_corner(corner)
   {
   }

   /**
    * デストラクタ
    */
   ~CLabelPainter()
   {
      Clear();
   }

   /**
    * スタイル設定
    */
   void SetStyle(string font_name, int font_size, color col)
   {
      m_font_name = font_name;
      m_font_size = font_size;
      m_color = col;
   }

   /**
    * ラベル描画
    */
   bool Draw(string id, string text, int x, int y)
   {
      string name = m_prefix + id;

      if(ObjectFind(0, name) < 0)
      {
         if(!ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0)) return false;
         
         int size = ArraySize(m_names);
         ArrayResize(m_names, size + 1);
         m_names[size] = name;
      }

      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
      ObjectSetInteger(0, name, OBJPROP_CORNER, m_corner);
      ObjectSetString(0, name, OBJPROP_TEXT, text);
      ObjectSetString(0, name, OBJPROP_FONT, m_font_name);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, m_font_size);
      ObjectSetInteger(0, name, OBJPROP_COLOR, m_color);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_SELECTED, false);
      ObjectSetInteger(0, name, OBJPROP_ZORDER, 100);

      return true;
   }

   /**
    * クリア
    */
   void Clear()
   {
      for(int i = ArraySize(m_names) - 1; i >= 0; i--)
      {
         ObjectDelete(0, m_names[i]);
      }
      ArrayFree(m_names);
   }
};

#endif
